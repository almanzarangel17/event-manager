import { notFound } from "next/navigation";

import {
  createBrand,
  setBrandStatus,
  setCompanyStatus,
  updateBrand,
  updateCompany,
} from "@/app/catalog/actions";
import { requireCatalogContext } from "@/modules/catalog/service";

type PageProps = {
  params: Promise<{ id: string }>;
  searchParams: Promise<Record<string, string | string[] | undefined>>;
};

export default async function CompanyDetailPage({
  params,
  searchParams,
}: PageProps) {
  const { id } = await params;
  const query = await searchParams;
  const context = await requireCatalogContext();
  const { data: company } = await context.supabase
    .from("companies")
    .select("id, code, name, status, logo_url, archived_at")
    .eq("id", id)
    .maybeSingle();

  if (!company) notFound();

  const { data: brands } = await context.supabase
    .from("brands")
    .select("id, name, status, logo_url")
    .eq("company_id", company.id)
    .order("name");

  return (
    <main className="mx-auto max-w-6xl px-6 py-10">
      <p className="font-mono text-xs text-sky-400">{company.code}</p>
      <h1 className="mt-2 text-3xl font-semibold">{company.name}</h1>
      <p className="mt-2 text-sm text-slate-400">
        Estado: {company.status === "active" ? "activa" : "archivada"}
      </p>

      {query.created === "1" || query.updated === "1" ? (
        <p className="mt-6 rounded-lg border border-emerald-700 bg-emerald-950 p-3 text-sm text-emerald-200">
          Cambios guardados y registrados en auditoría.
        </p>
      ) : null}
      {query.error ? (
        <p className="mt-6 rounded-lg border border-rose-800 bg-rose-950 p-3 text-sm text-rose-200">
          {query.error === "duplicate"
            ? "Ya existe un elemento activo con ese nombre."
            : "No se pudo completar la operación."}
        </p>
      ) : null}

      {context.canManage ? (
        <section className="mt-8 grid gap-6 lg:grid-cols-2">
          <form
            action={updateCompany}
            className="space-y-4 rounded-xl border border-slate-800 bg-slate-900 p-6"
          >
            <h2 className="font-semibold">Editar empresa</h2>
            <input name="id" type="hidden" value={company.id} />
            <input
              className="w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              defaultValue={company.name}
              maxLength={120}
              name="name"
              required
            />
            <input
              className="w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              defaultValue={company.logo_url ?? ""}
              name="logoUrl"
              placeholder="URL del logo"
              type="url"
            />
            <button
              className="rounded-lg bg-sky-500 px-4 py-2 font-medium text-slate-950"
              type="submit"
            >
              Guardar
            </button>
          </form>

          <form
            action={setCompanyStatus}
            className="rounded-xl border border-slate-800 bg-slate-900 p-6"
          >
            <h2 className="font-semibold">
              {company.status === "active"
                ? "Archivar empresa"
                : "Restaurar empresa"}
            </h2>
            <p className="mt-2 text-sm text-slate-400">
              El historial no se elimina. Restaurar puede fallar si ya existe
              otra empresa activa con el mismo nombre.
            </p>
            <input name="id" type="hidden" value={company.id} />
            <input
              name="archived"
              type="hidden"
              value={company.status === "active" ? "true" : "false"}
            />
            <button
              className="mt-5 rounded-lg border border-slate-600 px-4 py-2 text-sm"
              type="submit"
            >
              {company.status === "active" ? "Archivar" : "Restaurar"}
            </button>
          </form>
        </section>
      ) : null}

      <section className="mt-12">
        <h2 className="text-xl font-semibold">Marcas</h2>

        {context.canManage && company.status === "active" ? (
          <form
            action={createBrand}
            className="mt-4 grid gap-4 rounded-xl border border-slate-800 bg-slate-900 p-5 md:grid-cols-[1fr_1fr_auto]"
          >
            <input name="companyId" type="hidden" value={company.id} />
            <input
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              maxLength={120}
              name="name"
              placeholder="Nombre de la marca"
              required
            />
            <input
              className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              name="logoUrl"
              placeholder="URL del logo"
              type="url"
            />
            <button
              className="rounded-lg bg-sky-500 px-4 py-2 font-medium text-slate-950"
              type="submit"
            >
              Crear marca
            </button>
          </form>
        ) : null}

        <div className="mt-5 space-y-4">
          {brands?.map((brand) => (
            <article
              className="rounded-xl border border-slate-800 bg-slate-900 p-5"
              key={brand.id}
            >
              {context.canManage ? (
                <div className="grid gap-3 lg:grid-cols-[1fr_1fr_auto_auto]">
                  <form
                    action={updateBrand}
                    className="contents"
                    id={`brand-${brand.id}`}
                  >
                    <input name="companyId" type="hidden" value={company.id} />
                    <input name="id" type="hidden" value={brand.id} />
                    <input
                      className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
                      defaultValue={brand.name}
                      name="name"
                      required
                    />
                    <input
                      className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
                      defaultValue={brand.logo_url ?? ""}
                      name="logoUrl"
                      placeholder="URL del logo"
                      type="url"
                    />
                    <button
                      className="rounded-lg border border-sky-700 px-3 py-2 text-sm text-sky-200"
                      type="submit"
                    >
                      Guardar
                    </button>
                  </form>
                  <form action={setBrandStatus}>
                    <input name="companyId" type="hidden" value={company.id} />
                    <input name="id" type="hidden" value={brand.id} />
                    <input
                      name="archived"
                      type="hidden"
                      value={brand.status === "active" ? "true" : "false"}
                    />
                    <button
                      className="rounded-lg border border-slate-700 px-3 py-2 text-sm"
                      type="submit"
                    >
                      {brand.status === "active" ? "Archivar" : "Restaurar"}
                    </button>
                  </form>
                </div>
              ) : (
                <p>
                  {brand.name} ·{" "}
                  {brand.status === "active" ? "activa" : "archivada"}
                </p>
              )}
            </article>
          ))}
        </div>
      </section>
    </main>
  );
}
