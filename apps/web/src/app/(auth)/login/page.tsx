import Link from "next/link";

import { login } from "../actions";

const errorMessages: Record<string, string> = {
  authentication_required: "Inicia sesión para continuar.",
  invalid_credentials: "Correo o contraseña incorrectos.",
  invalid_input: "Revisa los datos e inténtalo nuevamente.",
  no_membership: "Tu cuenta no tiene acceso activo a una organización.",
};

type LoginPageProps = {
  searchParams: Promise<{ error?: string }>;
};

export default async function LoginPage({ searchParams }: LoginPageProps) {
  const { error } = await searchParams;
  const message = error ? errorMessages[error] : undefined;

  return (
    <main className="flex min-h-screen items-center justify-center bg-slate-950 px-4 py-12">
      <section className="w-full max-w-md rounded-2xl border border-slate-800 bg-slate-900 p-8 shadow-2xl">
        <p className="text-sm font-semibold uppercase tracking-[0.2em] text-sky-400">
          Control de campañas
        </p>
        <h1 className="mt-3 text-3xl font-semibold text-white">
          Acceso interno
        </h1>
        <p className="mt-2 text-sm leading-6 text-slate-400">
          Usa la cuenta que recibió la invitación de la empresa.
        </p>

        {message ? (
          <p
            className="mt-6 rounded-lg border border-amber-500/30 bg-amber-500/10 p-3 text-sm text-amber-200"
            role="alert"
          >
            {message}
          </p>
        ) : null}

        <form action={login} className="mt-8 space-y-5">
          <label className="block text-sm font-medium text-slate-200">
            Correo
            <input
              className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2.5 text-white outline-none focus:border-sky-500 focus:ring-2 focus:ring-sky-500/30"
              name="email"
              type="email"
              autoComplete="email"
              maxLength={254}
              required
            />
          </label>

          <label className="block text-sm font-medium text-slate-200">
            Contraseña
            <input
              className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2.5 text-white outline-none focus:border-sky-500 focus:ring-2 focus:ring-sky-500/30"
              name="password"
              type="password"
              autoComplete="current-password"
              maxLength={256}
              required
            />
          </label>

          <button
            className="w-full rounded-lg bg-sky-500 px-4 py-2.5 font-semibold text-slate-950 transition hover:bg-sky-400 focus:outline-none focus:ring-2 focus:ring-sky-300"
            type="submit"
          >
            Iniciar sesión
          </button>
        </form>

        <Link
          className="mt-6 inline-block text-sm text-sky-400 hover:text-sky-300"
          href="/forgot-password"
        >
          Olvidé mi contraseña
        </Link>
      </section>
    </main>
  );
}
