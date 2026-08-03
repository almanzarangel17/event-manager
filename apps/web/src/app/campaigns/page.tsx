import Link from "next/link";

import { campaignStatusSchema } from "@/modules/campaigns/contracts";
import { requireCampaignContext } from "@/modules/campaigns/service";
import { postgresUuidSchema } from "@/lib/contracts";

type PageProps = {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
};

function singleValue(value: string | string[] | undefined) {
  return Array.isArray(value) ? value[0] : value;
}

export default async function CampaignsPage({ searchParams }: PageProps) {
  const params = await searchParams;
  const status = campaignStatusSchema.safeParse(singleValue(params.status));
  const companyId = postgresUuidSchema.safeParse(singleValue(params.company));
  const search = singleValue(params.q)?.trim().slice(0, 80);
  const context = await requireCampaignContext();

  let campaignsQuery = context.supabase
    .from("campaigns")
    .select(
      "id, code, name, status, currency, budget, start_date, end_date, version, company_id, companies(name), brands(name)",
    )
    .order("updated_at", { ascending: false })
    .limit(100);

  if (status.success) campaignsQuery = campaignsQuery.eq("status", status.data);
  if (companyId.success) {
    campaignsQuery = campaignsQuery.eq("company_id", companyId.data);
  }
  if (search) campaignsQuery = campaignsQuery.ilike("name", `%${search}%`);

  const [{ data: campaigns }, { data: companies }] = await Promise.all([
    campaignsQuery,
    context.supabase
      .from("companies")
      .select("id, name")
      .eq("status", "active")
      .order("name")
      .limit(100),
  ]);

  return (
    <main className="mx-auto max-w-7xl px-6 py-10">
      <div className="flex flex-wrap items-end justify-between gap-4">
        <div>
          <p className="text-sm font-medium text-sky-400">Operación</p>
          <h1 className="mt-2 text-3xl font-semibold">Campañas</h1>
        </div>
        <Link
          className="rounded-lg bg-sky-500 px-4 py-2 font-medium text-slate-950"
          href="/campaigns/new"
        >
          Nueva campaña
        </Link>
        <Link className="quiet-action" href="/campaigns/import">
          Importar CSV/Excel
        </Link>
      </div>

      <form className="mt-8 grid gap-3 rounded-xl border border-slate-800 bg-slate-900 p-5 md:grid-cols-4">
        <input
          className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
          defaultValue={search}
          name="q"
          placeholder="Buscar por nombre"
        />
        <select
          className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
          defaultValue={status.success ? status.data : ""}
          name="status"
        >
          <option value="">Todos los estados</option>
          {campaignStatusSchema.options.map((value) => (
            <option key={value} value={value}>
              {value}
            </option>
          ))}
        </select>
        <select
          className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
          defaultValue={companyId.success ? companyId.data : ""}
          name="company"
        >
          <option value="">Todas las empresas</option>
          {companies?.map((company) => (
            <option key={company.id} value={company.id}>
              {company.name}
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

      <div className="mt-6 grid gap-4 lg:grid-cols-2">
        {campaigns?.map((campaign) => {
          const company = campaign.companies as unknown as {
            name: string;
          } | null;
          const brand = campaign.brands as unknown as { name: string } | null;

          return (
            <Link
              className="rounded-xl border border-slate-800 bg-slate-900 p-5 hover:border-sky-700"
              href={`/campaigns/${campaign.id}`}
              key={campaign.id}
            >
              <div className="flex items-start justify-between gap-4">
                <div>
                  <p className="font-mono text-xs text-sky-400">
                    {campaign.code}
                  </p>
                  <h2 className="mt-2 text-lg font-semibold">
                    {campaign.name}
                  </h2>
                  <p className="mt-1 text-sm text-slate-400">
                    {company?.name} · {brand?.name}
                  </p>
                </div>
                <span className="rounded-full bg-slate-800 px-2 py-1 text-xs">
                  {campaign.status}
                </span>
              </div>
              <p className="mt-5 text-sm">
                {Number(campaign.budget).toLocaleString("es-DO", {
                  maximumFractionDigits: 2,
                  minimumFractionDigits: 2,
                })}{" "}
                {campaign.currency}
              </p>
            </Link>
          );
        })}
      </div>

      {!campaigns?.length ? (
        <p className="mt-8 rounded-xl border border-dashed border-slate-700 p-8 text-center text-slate-400">
          No hay campañas que coincidan con los filtros dentro de tu alcance.
        </p>
      ) : null}
    </main>
  );
}
