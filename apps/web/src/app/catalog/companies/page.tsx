import Link from "next/link";

import { createCompany } from "@/app/catalog/actions";
import { requireCatalogContext } from "@/modules/catalog/service";

type PageProps = {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
};

export default async function CompaniesPage({ searchParams }: PageProps) {
  const params = await searchParams;
  const context = await requireCatalogContext();
  const { data: companies } = await context.supabase
    .from("companies")
    .select("id, code, name, status, logo_url, created_at")
    .order("name")
    .limit(100);

  return (
    <main className="mx-auto max-w-6xl px-6 py-10">
      <p className="text-sm font-medium text-sky-400">Catálogo de clientes</p>
      <h1 className="mt-2 text-3xl font-semibold">Empresas</h1>
      <p className="mt-3 text-slate-400">
        Los elementos archivados conservan su historial y pueden restaurarse.
      </p>

      {params.error ? (
        <p className="mt-6 rounded-lg border border-rose-800 bg-rose-950 p-3 text-sm text-rose-200">
          {params.error === "duplicate"
            ? "Ya existe una empresa activa con ese nombre."
            : "No se pudo completar la operación."}
        </p>
      ) : null}

      {context.canManage ? (
        <form
          action={createCompany}
          className="mt-8 grid gap-4 rounded-xl border border-slate-800 bg-slate-900 p-6 md:grid-cols-[1fr_1fr_auto]"
        >
          <label>
            <span className="text-sm text-slate-300">Nombre</span>
            <input
              className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              maxLength={120}
              name="name"
              required
            />
          </label>
          <label>
            <span className="text-sm text-slate-300">
              URL del logo (opcional)
            </span>
            <input
              className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
              name="logoUrl"
              type="url"
            />
          </label>
          <button
            className="self-end rounded-lg bg-sky-500 px-4 py-2 font-medium text-slate-950"
            type="submit"
          >
            Crear empresa
          </button>
        </form>
      ) : null}

      <div className="mt-8 grid gap-4 md:grid-cols-2">
        {companies?.map((company) => (
          <Link
            className="rounded-xl border border-slate-800 bg-slate-900 p-5 hover:border-sky-700"
            href={`/catalog/companies/${company.id}`}
            key={company.id}
          >
            <div className="flex items-start justify-between gap-4">
              <div>
                <p className="font-mono text-xs text-sky-400">{company.code}</p>
                <h2 className="mt-2 text-lg font-semibold">{company.name}</h2>
              </div>
              <span
                className={`rounded-full px-2 py-1 text-xs ${
                  company.status === "active"
                    ? "bg-emerald-950 text-emerald-300"
                    : "bg-slate-800 text-slate-400"
                }`}
              >
                {company.status === "active" ? "Activa" : "Archivada"}
              </span>
            </div>
          </Link>
        ))}
      </div>

      {!companies?.length ? (
        <p className="mt-8 rounded-xl border border-dashed border-slate-700 p-8 text-center text-slate-400">
          No hay empresas visibles dentro de tu alcance.
        </p>
      ) : null}
    </main>
  );
}
