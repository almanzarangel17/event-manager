import Link from "next/link";
import { notFound } from "next/navigation";

import {
  recordMetric,
  reopenCampaign,
  transitionCampaign,
  updateCampaign,
} from "@/app/campaigns/actions";
import { createChangeRequest } from "@/app/changes/actions";
import { requireCampaignContext } from "@/modules/campaigns/service";

type PageProps = {
  params: Promise<{ id: string }>;
  searchParams: Promise<Record<string, string | string[] | undefined>>;
};

const transitions: Record<string, string[]> = {
  active: ["paused", "completed", "cancelled"],
  approved: ["scheduled", "active", "cancelled"],
  cancelled: ["archived"],
  completed: ["archived"],
  draft: ["pending_approval", "archived"],
  paused: ["active", "completed", "cancelled"],
  pending_approval: ["approved", "draft", "cancelled"],
  scheduled: ["active", "cancelled"],
};

function formatMetric(value: unknown, suffix = "") {
  if (value === null || value === undefined) return "No disponible";
  return `${Number(value).toLocaleString("es-DO", {
    maximumFractionDigits: 4,
  })}${suffix}`;
}

export default async function CampaignDetailPage({
  params,
  searchParams,
}: PageProps) {
  const { id } = await params;
  const query = await searchParams;
  const context = await requireCampaignContext();
  const { data: campaign } = await context.supabase
    .from("campaigns")
    .select(
      "id, organization_id, company_id, brand_id, code, name, campaign_type, start_date, end_date, currency, budget, status, owner_user_id, version, created_at, updated_at",
    )
    .eq("id", id)
    .maybeSingle();

  if (!campaign) notFound();

  const [
    { data: company },
    { data: brand },
    { data: selectedPlatforms },
    { data: availablePlatforms },
    { data: memberships },
    { data: profiles },
    { data: metrics },
    { data: activity },
  ] = await Promise.all([
    context.supabase
      .from("companies")
      .select("name")
      .eq("id", campaign.company_id)
      .maybeSingle(),
    context.supabase
      .from("brands")
      .select("name")
      .eq("id", campaign.brand_id)
      .maybeSingle(),
    context.supabase
      .from("campaign_platforms")
      .select("platform_id")
      .eq("campaign_id", campaign.id),
    context.supabase
      .from("platforms")
      .select("id, code, name, status")
      .order("name"),
    context.supabase
      .from("memberships")
      .select("user_id, role")
      .eq("status", "active"),
    context.supabase.from("profiles").select("id, full_name"),
    context.supabase
      .from("campaign_metrics")
      .select(
        "id, platform_id, period_start, period_end, as_of_date, source, currency, spend, impressions, clicks, leads, acquisitions, conversions, revenue, ctr, cpl, cpa, roas, created_at",
      )
      .eq("campaign_id", campaign.id)
      .order("as_of_date", { ascending: false })
      .limit(50),
    context.supabase
      .from("audit_events")
      .select("id, action, created_at, after_data")
      .eq("entity_id", campaign.id)
      .order("created_at", { ascending: false })
      .limit(20),
  ]);
  const selectedPlatformIds = new Set(
    selectedPlatforms?.map((item) => item.platform_id) ?? [],
  );
  const profileNames = new Map(
    profiles?.map((profile) => [profile.id, profile.full_name]) ?? [],
  );
  const canEdit =
    context.canManage || campaign.owner_user_id === context.userId;
  const canRecordMetric =
    canEdit && ["active", "paused", "completed"].includes(campaign.status);
  const nextStates = transitions[campaign.status] ?? [];

  return (
    <main className="mx-auto max-w-7xl px-6 py-10">
      <div className="flex flex-wrap items-start justify-between gap-4">
        <div>
          <p className="font-mono text-xs text-sky-400">{campaign.code}</p>
          <h1 className="mt-2 text-3xl font-semibold">{campaign.name}</h1>
          <p className="mt-2 text-slate-400">
            {company?.name} · {brand?.name} · versión {campaign.version}
          </p>
        </div>
        <span className="rounded-full bg-slate-800 px-3 py-1 text-sm">
          {campaign.status}
        </span>
      </div>

      {query.created === "1" ||
      query.updated === "1" ||
      query.metric === "1" ? (
        <p className="mt-6 rounded-lg border border-emerald-700 bg-emerald-950 p-3 text-sm text-emerald-200">
          Operación guardada correctamente.
        </p>
      ) : null}
      {query.error ? (
        <p className="mt-6 rounded-lg border border-rose-800 bg-rose-950 p-3 text-sm text-rose-200">
          {query.error === "conflict"
            ? "Otra persona modificó esta campaña. Recarga antes de intentarlo nuevamente."
            : "No se pudo completar la operación; revisa los datos y el estado actual."}
        </p>
      ) : null}

      <section className="mt-8 grid gap-4 md:grid-cols-4">
        {[
          [
            "Presupuesto",
            `${formatMetric(campaign.budget)} ${campaign.currency}`,
          ],
          ["Periodo", `${campaign.start_date} — ${campaign.end_date}`],
          ["Tipo", campaign.campaign_type],
          [
            "Responsable",
            profileNames.get(campaign.owner_user_id) ?? campaign.owner_user_id,
          ],
        ].map(([label, value]) => (
          <article
            className="rounded-xl border border-slate-800 bg-slate-900 p-5"
            key={label}
          >
            <p className="text-xs text-slate-400">{label}</p>
            <p className="mt-2 text-sm font-medium">{value}</p>
          </article>
        ))}
      </section>

      <Link
        className="mt-6 inline-block rounded-lg border border-sky-700 px-4 py-2 text-sky-200"
        href={`/campaigns/${campaign.id}/collaboration`}
      >
        Abrir tareas, comentarios y archivos
      </Link>

      {canEdit && campaign.status === "draft" ? (
        <section className="mt-10">
          <h2 className="text-xl font-semibold">Editar borrador</h2>
          <form
            action={updateCampaign}
            className="mt-4 grid gap-4 rounded-xl border border-slate-800 bg-slate-900 p-6 md:grid-cols-2"
          >
            <input name="campaignId" type="hidden" value={campaign.id} />
            <input name="brandId" type="hidden" value={campaign.brand_id} />
            <input
              name="expectedVersion"
              type="hidden"
              value={campaign.version}
            />
            <input
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2 md:col-span-2"
              defaultValue={campaign.name}
              name="name"
              required
            />
            <input
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              defaultValue={campaign.campaign_type}
              name="campaignType"
              required
            />
            <select
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              defaultValue={campaign.owner_user_id}
              name="ownerUserId"
            >
              {memberships?.map((membership) => (
                <option key={membership.user_id} value={membership.user_id}>
                  {profileNames.get(membership.user_id) ?? membership.user_id}
                </option>
              ))}
            </select>
            <input
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              defaultValue={campaign.start_date}
              name="startDate"
              required
              type="date"
            />
            <input
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              defaultValue={campaign.end_date}
              name="endDate"
              required
              type="date"
            />
            <input
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              defaultValue={campaign.budget}
              min="0"
              name="budget"
              required
              step="0.01"
              type="number"
            />
            <input
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2 uppercase"
              defaultValue={campaign.currency}
              maxLength={3}
              name="currency"
              required
            />
            <fieldset className="md:col-span-2">
              <legend className="text-sm text-slate-300">Plataformas</legend>
              <div className="mt-3 flex flex-wrap gap-4">
                {availablePlatforms?.map((platform) => (
                  <label className="flex items-center gap-2" key={platform.id}>
                    <input
                      defaultChecked={selectedPlatformIds.has(platform.id)}
                      disabled={
                        platform.status !== "active" &&
                        !selectedPlatformIds.has(platform.id)
                      }
                      name="platformIds"
                      type="checkbox"
                      value={platform.id}
                    />
                    <span className="text-sm">{platform.name}</span>
                  </label>
                ))}
              </div>
            </fieldset>
            <button
              className="rounded-lg bg-sky-500 px-4 py-2 font-medium text-slate-950 md:col-span-2"
              type="submit"
            >
              Guardar versión
            </button>
          </form>
        </section>
      ) : null}

      {canEdit && nextStates.length ? (
        <section className="mt-10">
          <h2 className="text-xl font-semibold">Cambiar estado</h2>
          <form
            action={transitionCampaign}
            className="mt-4 grid gap-4 rounded-xl border border-slate-800 bg-slate-900 p-6 md:grid-cols-[220px_1fr_auto]"
          >
            <input name="campaignId" type="hidden" value={campaign.id} />
            <input
              name="expectedVersion"
              type="hidden"
              value={campaign.version}
            />
            <select
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              name="target"
            >
              {nextStates.map((state) => (
                <option key={state} value={state}>
                  {state}
                </option>
              ))}
            </select>
            <input
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              minLength={5}
              name="reason"
              placeholder="Motivo del cambio"
              required
            />
            <button
              className="rounded-lg border border-sky-700 px-4 py-2 text-sky-200"
              type="submit"
            >
              Aplicar
            </button>
          </form>
        </section>
      ) : null}

      {context.canManage &&
      ["completed", "cancelled", "archived"].includes(campaign.status) ? (
        <form
          action={reopenCampaign}
          className="mt-6 grid gap-4 rounded-xl border border-amber-800 bg-amber-950/30 p-6 md:grid-cols-[1fr_auto]"
        >
          <input name="campaignId" type="hidden" value={campaign.id} />
          <input
            name="expectedVersion"
            type="hidden"
            value={campaign.version}
          />
          <input
            className="rounded-lg border border-amber-800 bg-slate-950 px-3 py-2"
            minLength={5}
            name="reason"
            placeholder="Motivo obligatorio para reabrir"
            required
          />
          <button
            className="rounded-lg bg-amber-500 px-4 py-2 font-medium text-slate-950"
            type="submit"
          >
            Reabrir campaña
          </button>
        </form>
      ) : null}

      {canEdit && campaign.status !== "archived" ? (
        <section className="mt-10" id="request-change">
          <h2 className="text-xl font-semibold">Solicitar cambio protegido</h2>
          <p className="mt-2 text-sm text-slate-400">
            Completa solo los valores que deseas cambiar. Nada se aplicará antes
            de completar la ruta de aprobación.
          </p>
          <form
            action={createChangeRequest}
            className="mt-4 grid gap-4 rounded-xl border border-slate-800 bg-slate-900 p-6 md:grid-cols-2"
          >
            <input name="campaignId" type="hidden" value={campaign.id} />
            <input
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              name="name"
              placeholder={`Nombre actual: ${campaign.name}`}
            />
            <input
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              name="campaignType"
              placeholder={`Tipo actual: ${campaign.campaign_type}`}
            />
            <input
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              name="startDate"
              type="date"
            />
            <input
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              name="endDate"
              type="date"
            />
            <input
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              min="0"
              name="budget"
              placeholder={`Presupuesto actual: ${campaign.budget}`}
              step="0.01"
              type="number"
            />
            <input
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              minLength={5}
              name="reason"
              placeholder="Motivo de negocio"
              required
            />
            <button
              className="rounded-lg bg-sky-500 px-4 py-2 font-medium text-slate-950 md:col-span-2"
              type="submit"
            >
              Crear solicitud
            </button>
          </form>
        </section>
      ) : null}

      <section className="mt-12">
        <h2 className="text-xl font-semibold">Métricas históricas</h2>
        {canRecordMetric ? (
          <form
            action={recordMetric}
            className="mt-4 grid gap-4 rounded-xl border border-slate-800 bg-slate-900 p-6 md:grid-cols-4"
          >
            <input name="campaignId" type="hidden" value={campaign.id} />
            <input
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              name="periodStart"
              required
              type="date"
            />
            <input
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              name="periodEnd"
              required
              type="date"
            />
            <input
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              name="asOfDate"
              required
              type="date"
            />
            <select
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              name="platformId"
            >
              <option value="">Todas las plataformas</option>
              {availablePlatforms
                ?.filter((platform) => selectedPlatformIds.has(platform.id))
                .map((platform) => (
                  <option key={platform.id} value={platform.id}>
                    {platform.name}
                  </option>
                ))}
            </select>
            {[
              ["spend", "Gasto", "0.01"],
              ["impressions", "Impresiones", "1"],
              ["clicks", "Clics", "1"],
              ["leads", "Leads", "1"],
              ["conversions", "Conversiones", "1"],
              ["acquisitions", "Adquisiciones", "1"],
              ["revenue", "Ingresos (opcional)", "0.01"],
            ].map(([name, placeholder, step]) => (
              <input
                className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
                key={name}
                min="0"
                name={name}
                placeholder={placeholder}
                required={name !== "revenue"}
                step={step}
                type="number"
              />
            ))}
            <input
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              name="source"
              placeholder="Fuente"
              required
            />
            <button
              className="rounded-lg bg-sky-500 px-4 py-2 font-medium text-slate-950 md:col-span-4"
              type="submit"
            >
              Registrar observación
            </button>
          </form>
        ) : null}

        <div className="mt-6 space-y-4">
          {metrics?.map((metric) => (
            <article
              className="rounded-xl border border-slate-800 bg-slate-900 p-5"
              key={metric.id}
            >
              <div className="flex flex-wrap justify-between gap-3">
                <div>
                  <p className="font-medium">
                    {metric.period_start} — {metric.period_end}
                  </p>
                  <p className="mt-1 text-sm text-slate-400">
                    Corte {metric.as_of_date} · {metric.source}
                  </p>
                </div>
                <p>
                  {formatMetric(metric.spend)} {metric.currency}
                </p>
              </div>
              <div className="mt-4 grid grid-cols-2 gap-3 text-sm md:grid-cols-4">
                <p>CTR: {formatMetric(metric.ctr, "%")}</p>
                <p>CPL: {formatMetric(metric.cpl)}</p>
                <p>CPA: {formatMetric(metric.cpa)}</p>
                <p>ROAS: {formatMetric(metric.roas)}</p>
              </div>
            </article>
          ))}
          {!metrics?.length ? (
            <p className="rounded-xl border border-dashed border-slate-700 p-6 text-center text-slate-400">
              Todavía no hay mediciones registradas.
            </p>
          ) : null}
        </div>
      </section>

      {activity?.length ? (
        <section className="mt-12">
          <h2 className="text-xl font-semibold">Actividad auditada</h2>
          <ul className="mt-4 space-y-2 text-sm text-slate-400">
            {activity.map((event) => (
              <li
                className="rounded-lg border border-slate-800 px-4 py-3"
                key={event.id}
              >
                {event.action} ·{" "}
                {new Date(event.created_at).toLocaleString("es-DO")}
              </li>
            ))}
          </ul>
        </section>
      ) : null}
    </main>
  );
}
