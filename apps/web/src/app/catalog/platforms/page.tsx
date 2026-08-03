import {
  createPlatform,
  setPlatformStatus,
  updatePlatform,
} from "@/app/catalog/actions";
import { requireCatalogContext } from "@/modules/catalog/service";

type PageProps = {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
};

export default async function PlatformsPage({ searchParams }: PageProps) {
  const params = await searchParams;
  const context = await requireCatalogContext();
  const { data: platforms } = await context.supabase
    .from("platforms")
    .select("id, code, name, status")
    .order("name")
    .limit(100);

  return (
    <main className="mx-auto max-w-6xl px-6 py-10">
      <p className="text-sm font-medium text-sky-400">Catálogo operativo</p>
      <h1 className="mt-2 text-3xl font-semibold">Plataformas</h1>
      <p className="mt-3 text-slate-400">
        Deshabilitar una plataforma impide usarla en campañas nuevas sin
        eliminar asociaciones históricas.
      </p>

      {params.updated === "1" ? (
        <p className="mt-6 rounded-lg border border-emerald-700 bg-emerald-950 p-3 text-sm text-emerald-200">
          Catálogo actualizado.
        </p>
      ) : null}
      {params.error ? (
        <p className="mt-6 rounded-lg border border-rose-800 bg-rose-950 p-3 text-sm text-rose-200">
          {params.error === "duplicate"
            ? "El código o nombre ya está en uso."
            : "No se pudo completar la operación."}
        </p>
      ) : null}

      {context.canManage ? (
        <form
          action={createPlatform}
          className="mt-8 grid gap-4 rounded-xl border border-slate-800 bg-slate-900 p-5 md:grid-cols-[180px_1fr_auto]"
        >
          <input
            className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
            maxLength={24}
            name="code"
            placeholder="Código"
            required
          />
          <input
            className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
            maxLength={120}
            name="name"
            placeholder="Nombre"
            required
          />
          <button
            className="rounded-lg bg-sky-500 px-4 py-2 font-medium text-slate-950"
            type="submit"
          >
            Crear
          </button>
        </form>
      ) : null}

      <div className="mt-6 space-y-4">
        {platforms?.map((platform) => (
          <article
            className="rounded-xl border border-slate-800 bg-slate-900 p-5"
            key={platform.id}
          >
            {context.canManage ? (
              <div className="grid gap-3 lg:grid-cols-[180px_1fr_auto_auto]">
                <form action={updatePlatform} className="contents">
                  <input name="id" type="hidden" value={platform.id} />
                  <input
                    className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
                    defaultValue={platform.code}
                    name="code"
                    required
                  />
                  <input
                    className="rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
                    defaultValue={platform.name}
                    name="name"
                    required
                  />
                  <button
                    className="rounded-lg border border-sky-700 px-3 py-2 text-sm text-sky-200"
                    type="submit"
                  >
                    Guardar
                  </button>
                </form>
                <form action={setPlatformStatus}>
                  <input name="id" type="hidden" value={platform.id} />
                  <input
                    name="archived"
                    type="hidden"
                    value={platform.status === "active" ? "true" : "false"}
                  />
                  <button
                    className="rounded-lg border border-slate-700 px-3 py-2 text-sm"
                    type="submit"
                  >
                    {platform.status === "active"
                      ? "Deshabilitar"
                      : "Restaurar"}
                  </button>
                </form>
              </div>
            ) : (
              <p>
                {platform.code} · {platform.name} · {platform.status}
              </p>
            )}
          </article>
        ))}
      </div>
    </main>
  );
}
