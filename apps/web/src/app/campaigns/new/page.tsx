import { createCampaign } from "@/app/campaigns/actions";
import { requireCampaignContext } from "@/modules/campaigns/service";

type PageProps = {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
};

export default async function NewCampaignPage({ searchParams }: PageProps) {
  const params = await searchParams;
  const context = await requireCampaignContext();
  const [
    { data: companies },
    { data: brands },
    { data: platforms },
    { data: memberships },
    { data: profiles },
  ] = await Promise.all([
    context.supabase
      .from("companies")
      .select("id, name")
      .eq("status", "active")
      .order("name")
      .limit(100),
    context.supabase
      .from("brands")
      .select("id, company_id, name")
      .eq("status", "active")
      .order("name")
      .limit(100),
    context.supabase
      .from("platforms")
      .select("id, code, name")
      .eq("status", "active")
      .order("name")
      .limit(100),
    context.supabase
      .from("memberships")
      .select("user_id, role")
      .eq("status", "active")
      .limit(100),
    context.supabase.from("profiles").select("id, full_name").limit(100),
  ]);
  const profileNames = new Map(
    profiles?.map((profile) => [profile.id, profile.full_name]) ?? [],
  );
  const companyNames = new Map(
    companies?.map((company) => [company.id, company.name]) ?? [],
  );

  return (
    <main className="mx-auto max-w-4xl px-6 py-10">
      <p className="text-sm font-medium text-sky-400">Nueva operación</p>
      <h1 className="mt-2 text-3xl font-semibold">Crear campaña</h1>

      {params.error ? (
        <p className="mt-6 rounded-lg border border-rose-800 bg-rose-950 p-3 text-sm text-rose-200">
          {params.error === "invalid_relation"
            ? "Verifica que la marca pertenezca a la empresa y que las plataformas estén activas."
            : "Revisa los campos obligatorios de la campaña."}
        </p>
      ) : null}

      <form
        action={createCampaign}
        className="mt-8 grid gap-5 rounded-xl border border-slate-800 bg-slate-900 p-6 md:grid-cols-2"
      >
        <label className="md:col-span-2">
          <span className="text-sm text-slate-300">Nombre</span>
          <input
            className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
            maxLength={160}
            name="name"
            required
          />
        </label>
        <label>
          <span className="text-sm text-slate-300">Empresa</span>
          <select
            className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
            name="companyId"
            required
          >
            <option value="">Seleccionar</option>
            {companies?.map((company) => (
              <option key={company.id} value={company.id}>
                {company.name}
              </option>
            ))}
          </select>
        </label>
        <label>
          <span className="text-sm text-slate-300">Marca</span>
          <select
            className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
            name="brandId"
            required
          >
            <option value="">Seleccionar</option>
            {brands?.map((brand) => (
              <option key={brand.id} value={brand.id}>
                {companyNames.get(brand.company_id)} · {brand.name}
              </option>
            ))}
          </select>
        </label>
        <label>
          <span className="text-sm text-slate-300">Tipo</span>
          <input
            className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
            maxLength={80}
            name="campaignType"
            placeholder="Performance, awareness…"
            required
          />
        </label>
        <label>
          <span className="text-sm text-slate-300">Responsable</span>
          <select
            className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
            name="ownerUserId"
            required
          >
            {memberships?.map((membership) => (
              <option key={membership.user_id} value={membership.user_id}>
                {profileNames.get(membership.user_id) ?? membership.user_id} ·{" "}
                {membership.role}
              </option>
            ))}
          </select>
        </label>
        <label>
          <span className="text-sm text-slate-300">Inicio</span>
          <input
            className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
            name="startDate"
            required
            type="date"
          />
        </label>
        <label>
          <span className="text-sm text-slate-300">Final</span>
          <input
            className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
            name="endDate"
            required
            type="date"
          />
        </label>
        <label>
          <span className="text-sm text-slate-300">Presupuesto</span>
          <input
            className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
            min="0"
            name="budget"
            required
            step="0.01"
            type="number"
          />
        </label>
        <label>
          <span className="text-sm text-slate-300">Moneda ISO 4217</span>
          <input
            className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2 uppercase"
            defaultValue="DOP"
            maxLength={3}
            minLength={3}
            name="currency"
            required
          />
        </label>
        <fieldset className="md:col-span-2">
          <legend className="text-sm text-slate-300">Plataformas</legend>
          <div className="mt-3 flex flex-wrap gap-4">
            {platforms?.map((platform) => (
              <label className="flex items-center gap-2" key={platform.id}>
                <input name="platformIds" type="checkbox" value={platform.id} />
                <span className="text-sm">
                  {platform.code} · {platform.name}
                </span>
              </label>
            ))}
          </div>
        </fieldset>
        <button
          className="rounded-lg bg-sky-500 px-4 py-2 font-medium text-slate-950 md:col-span-2"
          type="submit"
        >
          Crear borrador
        </button>
      </form>
    </main>
  );
}
