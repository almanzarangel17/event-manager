import { updatePassword } from "../actions";

type UpdatePasswordPageProps = {
  searchParams: Promise<{ error?: string }>;
};

export default async function UpdatePasswordPage({
  searchParams,
}: UpdatePasswordPageProps) {
  const { error } = await searchParams;

  return (
    <main className="flex min-h-screen items-center justify-center bg-slate-950 px-4 py-12">
      <section className="w-full max-w-md rounded-2xl border border-slate-800 bg-slate-900 p-8">
        <h1 className="text-2xl font-semibold text-white">Nueva contraseña</h1>
        <p className="mt-3 text-sm leading-6 text-slate-400">
          Usa al menos 12 caracteres, mayúscula, minúscula, número y símbolo.
        </p>

        {error ? (
          <p
            className="mt-6 rounded-lg border border-amber-500/30 bg-amber-500/10 p-3 text-sm text-amber-200"
            role="alert"
          >
            No fue posible actualizarla. Revisa los requisitos o solicita un
            enlace nuevo.
          </p>
        ) : null}

        <form action={updatePassword} className="mt-8 space-y-5">
          <label className="block text-sm font-medium text-slate-200">
            Contraseña
            <input
              className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2.5 text-white"
              name="password"
              type="password"
              autoComplete="new-password"
              minLength={12}
              maxLength={128}
              required
            />
          </label>
          <label className="block text-sm font-medium text-slate-200">
            Confirmación
            <input
              className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2.5 text-white"
              name="confirmation"
              type="password"
              autoComplete="new-password"
              minLength={12}
              maxLength={128}
              required
            />
          </label>
          <button
            className="w-full rounded-lg bg-sky-500 px-4 py-2.5 font-semibold text-slate-950"
            type="submit"
          >
            Guardar contraseña
          </button>
        </form>
      </section>
    </main>
  );
}
