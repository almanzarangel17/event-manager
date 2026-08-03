import Link from "next/link";
import { notFound } from "next/navigation";

import {
  applyChangeRequest,
  decideApproval,
  reassignApproval,
  reviseChangeRequest,
  submitChangeRequest,
} from "@/app/changes/actions";
import { changeFieldLabels } from "@/modules/approvals/contracts";
import { requireCampaignContext } from "@/modules/campaigns/service";

type PageProps = {
  params: Promise<{ id: string }>;
  searchParams: Promise<Record<string, string | string[] | undefined>>;
};

function displayValue(value: unknown) {
  return value === null || value === undefined
    ? "—"
    : typeof value === "object"
      ? JSON.stringify(value)
      : String(value);
}

export default async function ChangeDetailPage({
  params,
  searchParams,
}: PageProps) {
  const { id } = await params;
  const query = await searchParams;
  const context = await requireCampaignContext();
  const { data: request } = await context.supabase
    .from("change_requests")
    .select(
      "id, campaign_id, requester_user_id, status, risk_level, required_approvals, current_revision_number, base_campaign_version, reason, campaigns(id, code, name, version)",
    )
    .eq("id", id)
    .maybeSingle();
  if (!request) notFound();

  const { data: revision } = await context.supabase
    .from("change_request_revisions")
    .select("id, revision_number")
    .eq("change_request_id", request.id)
    .eq("revision_number", request.current_revision_number)
    .maybeSingle();
  if (!revision) notFound();

  const [
    { data: fields },
    { data: steps },
    { data: decisions },
    { data: revisions },
    { data: memberships },
    { data: profiles },
  ] = await Promise.all([
    context.supabase
      .from("change_request_fields")
      .select("id, field_name, previous_value, proposed_value")
      .eq("revision_id", revision.id)
      .order("field_name"),
    context.supabase
      .from("approval_steps")
      .select("id, revision_id, step_number, approver_user_id, status, due_at")
      .eq("change_request_id", request.id)
      .order("step_number"),
    context.supabase
      .from("approval_decisions")
      .select("id, decision, actor_user_id, reason, created_at")
      .order("created_at"),
    context.supabase
      .from("change_request_revisions")
      .select("id, revision_number, reason, created_at")
      .eq("change_request_id", request.id)
      .order("revision_number"),
    context.supabase
      .from("memberships")
      .select("user_id, role")
      .eq("status", "active")
      .in("role", ["approver", "manager", "org_admin"]),
    context.supabase.from("profiles").select("id, full_name"),
  ]);
  const campaign = request.campaigns as unknown as {
    code: string;
    id: string;
    name: string;
    version: number;
  } | null;
  const names = new Map(
    profiles?.map((profile) => [profile.id, profile.full_name]) ?? [],
  );
  const revisionSteps =
    steps?.filter((step) => step.revision_id === revision.id) ?? [];
  const currentStep = revisionSteps.find(
    (step) =>
      step.status === "pending" && step.approver_user_id === context.userId,
  );
  const isRequester = request.requester_user_id === context.userId;
  const hasFeedback = Object.keys(query).length > 0;

  return (
    <main className="mx-auto max-w-6xl px-6 py-10">
      <div className="flex flex-wrap items-start justify-between gap-4">
        <div>
          <Link className="text-sm text-sky-400" href="/changes">
            ← Volver a solicitudes
          </Link>
          <p className="mt-5 font-mono text-xs text-sky-400">
            {campaign?.code ?? request.campaign_id}
          </p>
          <h1 className="mt-2 text-3xl font-semibold">
            {campaign?.name ?? "Solicitud protegida"}
          </h1>
          <p className="mt-2 text-slate-400">{request.reason}</p>
        </div>
        <div className="text-right">
          <span className="rounded-full bg-slate-800 px-3 py-1 text-sm">
            {request.status}
          </span>
          <p className="mt-3 text-xs text-slate-400">
            Riesgo {request.risk_level} · {request.required_approvals}{" "}
            aprobación(es)
          </p>
        </div>
      </div>

      {hasFeedback ? (
        <p
          className={`mt-6 rounded-lg border p-3 text-sm ${
            query.error || query.outcome === "conflict"
              ? "border-amber-800 bg-amber-950 text-amber-200"
              : "border-emerald-700 bg-emerald-950 text-emerald-200"
          }`}
        >
          {query.outcome === "conflict" || request.status === "conflict"
            ? "La campaña cambió durante la revisión. No se aplicó ningún campo."
            : query.error === "insufficient_approvers"
              ? "No hay suficientes aprobadores independientes activos."
              : query.error
                ? "La operación no pudo completarse con el estado actual."
                : "Operación registrada correctamente."}
        </p>
      ) : null}

      <section className="mt-8">
        <h2 className="text-xl font-semibold">
          Comparación · revisión {request.current_revision_number}
        </h2>
        <div className="mt-4 overflow-hidden rounded-xl border border-slate-800">
          <table className="w-full text-left text-sm">
            <thead className="bg-slate-900 text-slate-400">
              <tr>
                <th className="px-4 py-3">Campo</th>
                <th className="px-4 py-3">Anterior</th>
                <th className="px-4 py-3">Propuesto</th>
              </tr>
            </thead>
            <tbody>
              {fields?.map((field) => (
                <tr className="border-t border-slate-800" key={field.id}>
                  <td className="px-4 py-3 font-medium">
                    {changeFieldLabels[field.field_name] ?? field.field_name}
                  </td>
                  <td className="px-4 py-3 text-slate-400">
                    {displayValue(field.previous_value)}
                  </td>
                  <td className="px-4 py-3 text-emerald-300">
                    {displayValue(field.proposed_value)}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </section>

      <section className="mt-10">
        <h2 className="text-xl font-semibold">Ruta de aprobación</h2>
        <div className="mt-4 grid gap-3 md:grid-cols-2">
          {revisionSteps.map((step) => (
            <article
              className="rounded-xl border border-slate-800 bg-slate-900 p-5"
              key={step.id}
            >
              <p className="text-xs text-slate-400">
                Paso {step.step_number} · vence{" "}
                {new Date(step.due_at).toLocaleString("es-DO")}
              </p>
              <p className="mt-2 font-medium">
                {names.get(step.approver_user_id) ?? step.approver_user_id}
              </p>
              <p className="mt-2 text-sm">{step.status}</p>
            </article>
          ))}
        </div>
      </section>

      {isRequester && request.status === "draft" ? (
        <form
          action={submitChangeRequest}
          className="mt-8 rounded-xl border border-sky-800 bg-sky-950/30 p-5"
        >
          <input name="changeRequestId" type="hidden" value={request.id} />
          <button
            className="rounded-lg bg-sky-500 px-4 py-2 font-medium text-slate-950"
            type="submit"
          >
            Enviar a aprobación
          </button>
        </form>
      ) : null}

      {currentStep ? (
        <form
          action={decideApproval}
          className="mt-8 grid gap-4 rounded-xl border border-sky-800 bg-sky-950/30 p-6 md:grid-cols-[1fr_180px_auto]"
        >
          <input name="changeRequestId" type="hidden" value={request.id} />
          <input name="approvalStepId" type="hidden" value={currentStep.id} />
          <input
            className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
            minLength={5}
            name="reason"
            placeholder="Motivo u observaciones"
            required
          />
          <select
            className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
            name="decision"
          >
            <option value="approved">Aprobar</option>
            <option value="returned">Devolver</option>
            <option value="rejected">Rechazar</option>
          </select>
          <button
            className="rounded-lg bg-sky-500 px-4 py-2 font-medium text-slate-950"
            type="submit"
          >
            Registrar decisión
          </button>
        </form>
      ) : null}

      {context.canManage &&
      revisionSteps.some((step) => step.status === "pending") ? (
        <form
          action={reassignApproval}
          className="mt-6 grid gap-4 rounded-xl border border-slate-800 bg-slate-900 p-6 md:grid-cols-3"
        >
          <input name="changeRequestId" type="hidden" value={request.id} />
          <select
            className="rounded-lg bg-slate-950 px-3 py-2"
            name="approvalStepId"
          >
            {revisionSteps
              .filter((step) => step.status === "pending")
              .map((step) => (
                <option key={step.id} value={step.id}>
                  Paso {step.step_number}
                </option>
              ))}
          </select>
          <select
            className="rounded-lg bg-slate-950 px-3 py-2"
            name="newApproverUserId"
          >
            {memberships
              ?.filter(
                (membership) =>
                  membership.user_id !== request.requester_user_id,
              )
              .map((membership) => (
                <option key={membership.user_id} value={membership.user_id}>
                  {names.get(membership.user_id) ?? membership.user_id}
                </option>
              ))}
          </select>
          <input
            className="rounded-lg bg-slate-950 px-3 py-2"
            minLength={5}
            name="reason"
            placeholder="Motivo de reasignación"
            required
          />
          <button
            className="rounded-lg border border-sky-700 px-4 py-2 text-sky-200 md:col-span-3"
            type="submit"
          >
            Reasignar paso
          </button>
        </form>
      ) : null}

      {isRequester && request.status === "returned" ? (
        <section className="mt-10">
          <h2 className="text-xl font-semibold">Nueva revisión</h2>
          <ChangeRevisionForm requestId={request.id} />
        </section>
      ) : null}

      {isRequester && request.status === "approved" && campaign ? (
        <form
          action={applyChangeRequest}
          className="mt-8 rounded-xl border border-emerald-800 bg-emerald-950/30 p-6"
        >
          <input name="changeRequestId" type="hidden" value={request.id} />
          <input
            name="expectedVersion"
            type="hidden"
            value={campaign.version}
          />
          <input
            name="idempotencyKey"
            type="hidden"
            value={crypto.randomUUID()}
          />
          <button
            className="rounded-lg bg-emerald-500 px-4 py-2 font-medium text-slate-950"
            type="submit"
          >
            Aplicar todos los cambios
          </button>
        </form>
      ) : null}

      {request.status === "conflict" && campaign ? (
        <Link
          className="mt-8 inline-block rounded-lg bg-amber-500 px-4 py-2 font-medium text-slate-950"
          href={`/campaigns/${campaign.id}#request-change`}
        >
          Conciliar desde la versión {campaign.version}
        </Link>
      ) : null}

      {revisions && revisions.length > 1 ? (
        <section className="mt-12">
          <h2 className="text-xl font-semibold">Revisiones preservadas</h2>
          <ul className="mt-4 space-y-2 text-sm">
            {revisions.map((item) => (
              <li
                className="rounded-lg border border-slate-800 p-3"
                key={item.id}
              >
                Revisión {item.revision_number} · {item.reason}
              </li>
            ))}
          </ul>
        </section>
      ) : null}

      {decisions?.length ? (
        <section className="mt-12">
          <h2 className="text-xl font-semibold">Decisiones inmutables</h2>
          <ul className="mt-4 space-y-2 text-sm">
            {decisions.map((decision) => (
              <li
                className="rounded-lg border border-slate-800 p-3"
                key={decision.id}
              >
                {decision.decision} ·{" "}
                {names.get(decision.actor_user_id) ?? decision.actor_user_id} ·{" "}
                {decision.reason}
              </li>
            ))}
          </ul>
        </section>
      ) : null}
    </main>
  );
}

function ChangeRevisionForm({ requestId }: { requestId: string }) {
  return (
    <form
      action={reviseChangeRequest}
      className="mt-4 grid gap-4 rounded-xl border border-slate-800 bg-slate-900 p-6 md:grid-cols-2"
    >
      <input name="changeRequestId" type="hidden" value={requestId} />
      <input
        className="rounded-lg bg-slate-950 px-3 py-2"
        name="name"
        placeholder="Nuevo nombre"
      />
      <input
        className="rounded-lg bg-slate-950 px-3 py-2"
        name="campaignType"
        placeholder="Nuevo tipo"
      />
      <input
        className="rounded-lg bg-slate-950 px-3 py-2"
        name="startDate"
        type="date"
      />
      <input
        className="rounded-lg bg-slate-950 px-3 py-2"
        name="endDate"
        type="date"
      />
      <input
        className="rounded-lg bg-slate-950 px-3 py-2"
        min="0"
        name="budget"
        placeholder="Nuevo presupuesto"
        step="0.01"
        type="number"
      />
      <input
        className="rounded-lg bg-slate-950 px-3 py-2"
        minLength={5}
        name="reason"
        placeholder="Motivo de la revisión"
        required
      />
      <button
        className="rounded-lg bg-sky-500 px-4 py-2 font-medium text-slate-950 md:col-span-2"
        type="submit"
      >
        Guardar nueva revisión
      </button>
    </form>
  );
}
