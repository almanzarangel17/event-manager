import Link from "next/link";

import { requestPasswordReset } from "../actions";

type ForgotPasswordPageProps = {
  searchParams: Promise<{ sent?: string }>;
};

export default async function ForgotPasswordPage({
  searchParams,
}: ForgotPasswordPageProps) {
  const { sent } = await searchParams;

  return (
    <main className="flex min-h-screen items-center justify-center bg-slate-950 px-4 py-12">
      <section className="w-full max-w-md rounded-2xl border border-slate-800 bg-slate-900 p-8">
        <h1 className="text-2xl font-semibold text-white">
          Recuperar contraseña
        </h1>
        <p className="mt-3 text-sm leading-6 text-slate-400">
          Si el correo pertenece a una cuenta activa, enviaremos instrucciones.
        </p>

        {sent ? (
          <p
            className="mt-6 rounded-lg border border-emerald-500/30 bg-emerald-500/10 p-3 text-sm text-emerald-200"
            role="status"
          >
            Solicitud recibida. Revisa el correo y la carpeta de spam.
          </p>
        ) : (
          <form action={requestPasswordReset} className="mt-8 space-y-5">
            <label className="block text-sm font-medium text-slate-200">
              Correo
              <input
                className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2.5 text-white"
                name="email"
                type="email"
                autoComplete="email"
                maxLength={254}
                required
              />
            </label>
            <button
              className="w-full rounded-lg bg-sky-500 px-4 py-2.5 font-semibold text-slate-950"
              type="submit"
            >
              Enviar instrucciones
            </button>
          </form>
        )}

        <Link className="mt-6 inline-block text-sm text-sky-400" href="/login">
          Volver al inicio de sesión
        </Link>
      </section>
    </main>
  );
}
