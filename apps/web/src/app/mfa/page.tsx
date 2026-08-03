import { MfaForm } from "@/app/mfa/mfa-form";

type PageProps = {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
};

function safeNextPath(value: string | string[] | undefined) {
  const candidate = Array.isArray(value) ? value[0] : value;
  return candidate?.startsWith("/") && !candidate.startsWith("//")
    ? candidate
    : "/dashboard";
}

export default async function MfaPage({ searchParams }: PageProps) {
  const params = await searchParams;

  return (
    <main className="mx-auto flex min-h-screen max-w-lg flex-col justify-center px-6 py-12">
      <p className="text-sm font-medium text-sky-400">Seguridad de la cuenta</p>
      <h1 className="mt-2 text-3xl font-semibold">Verificación en dos pasos</h1>
      <p className="mt-3 text-slate-400">
        Las cuentas con permisos administrativos, gerenciales o de aprobación
        deben verificar un segundo factor.
      </p>
      <MfaForm nextPath={safeNextPath(params.next)} />
    </main>
  );
}
