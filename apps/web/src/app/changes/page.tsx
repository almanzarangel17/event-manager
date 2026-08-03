import Link from "next/link";

import { changeRequestStatusSchema } from "@/modules/approvals/contracts";
import { requireCampaignContext } from "@/modules/campaigns/service";

type PageProps = {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
};

export default async function ChangesPage({ searchParams }: PageProps) {
  const params = await searchParams;
  const rawStatus = Array.isArray(params.status)
    ? params.status[0]
    : params.status;
  const status = changeRequestStatusSchema.safeParse(rawStatus);
  const context = await requireCampaignContext();
  let requestQuery = context.supabase
    .from("change_requests")
    .select(
      "id, campaign_id, status, risk_level, required_approvals, current_revision_number, reason, updated_at, campaigns(code, name)",
    )
    .order("updated_at", { ascending: false })
    .limit(100);
  if (status.success) {
    requestQuery = requestQuery.eq("status", status.data);
  }
  const { data: requests } = await requestQuery;

  return (
    <main className="mx-auto max-w-7xl px-6 py-10">
      <div className="flex flex-wrap items-end justify-between gap-4">
        <div>
          <p className="text-sm font-medium text-sky-400">Control protegido</p>
          <h1 className="mt-2 text-3xl font-semibold">Solicitudes de cambio</h1>
          <p className="mt-2 text-sm text-slate-400">
            Solicitudes propias y aprobaciones asignadas.
          </p>
        </div>
        <form className="flex gap-2">
          <select
            className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
            defaultValue={status.success ? status.data : ""}
            name="status"
          >
            <option value="">Todos los estados</option>
            {changeRequestStatusSchema.options.map((value) => (
              <option key={value} value={value}>
                {value}
              </option>
            ))}
          </select>
          <button
            className="rounded-lg border border-sky-700 px-4 py-2 text-sky-200"
            type="submit"
          >
            Filtrar
          </button>
        </form>
      </div>

      <div className="mt-8 grid gap-4 lg:grid-cols-2">
        {requests?.map((request) => {
          const campaign = request.campaigns as unknown as {
            code: string;
            name: string;
          } | null;
          return (
            <Link
              className="rounded-xl border border-slate-800 bg-slate-900 p-5 hover:border-sky-700"
              href={`/changes/${request.id}`}
              key={request.id}
            >
              <div className="flex items-start justify-between gap-4">
                <div>
                  <p className="font-mono text-xs text-sky-400">
                    {campaign?.code ?? request.campaign_id}
                  </p>
                  <h2 className="mt-2 font-semibold">
                    {campaign?.name ?? "Campaña protegida"}
                  </h2>
                </div>
                <span className="rounded-full bg-slate-800 px-2 py-1 text-xs">
                  {request.status}
                </span>
              </div>
              <p className="mt-4 text-sm text-slate-300">{request.reason}</p>
              <p className="mt-4 text-xs text-slate-400">
                Riesgo {request.risk_level} · {request.required_approvals}{" "}
                aprobación(es) · revisión {request.current_revision_number}
              </p>
            </Link>
          );
        })}
      </div>
      {!requests?.length ? (
        <p className="mt-8 rounded-xl border border-dashed border-slate-700 p-8 text-center text-slate-400">
          No hay solicitudes visibles con ese filtro.
        </p>
      ) : null}
    </main>
  );
}
