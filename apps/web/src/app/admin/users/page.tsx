import {
  changeMemberRole,
  inviteMember,
  suspendMember,
} from "@/app/admin/actions";
import { createClient } from "@/infrastructure/supabase/server";

type PageProps = {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
};

export default async function UsersPage({ searchParams }: PageProps) {
  const params = await searchParams;
  const supabase = await createClient();
  const { data: memberships } = await supabase
    .from("memberships")
    .select("id, user_id, role, status, invited_at, activated_at")
    .order("created_at", { ascending: true })
    .limit(100);

  return (
    <main className="mx-auto max-w-5xl px-6 py-10">
      <p className="text-sm font-medium text-sky-400">Acceso interno</p>
      <h1 className="mt-2 text-3xl font-semibold">Invitar integrante</h1>
      <p className="mt-3 max-w-2xl text-slate-400">
        El enlace es de un solo uso. La membresía permanece pendiente hasta que
        la persona acepte la invitación.
      </p>

      {params.invited === "1" ? (
        <p className="mt-6 rounded-lg border border-emerald-700 bg-emerald-950 p-3 text-sm text-emerald-200">
          Invitación procesada correctamente.
        </p>
      ) : null}
      {params.updated === "1" || params.suspended === "1" ? (
        <p className="mt-6 rounded-lg border border-emerald-700 bg-emerald-950 p-3 text-sm text-emerald-200">
          Membresía actualizada y registrada en auditoría.
        </p>
      ) : null}
      {params.error ? (
        <p className="mt-6 rounded-lg border border-rose-800 bg-rose-950 p-3 text-sm text-rose-200">
          No se pudo procesar la invitación. Revisa los datos o inténtalo más
          tarde.
        </p>
      ) : null}

      <form
        action={inviteMember}
        className="mt-8 max-w-xl space-y-5 rounded-xl border border-slate-800 bg-slate-900 p-6"
      >
        <label className="block">
          <span className="text-sm text-slate-300">Correo corporativo</span>
          <input
            className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
            name="email"
            required
            type="email"
          />
        </label>
        <label className="block">
          <span className="text-sm text-slate-300">Rol inicial</span>
          <select
            className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
            defaultValue="collaborator"
            name="role"
          >
            <option value="collaborator">Colaborador</option>
            <option value="approver">Aprobador</option>
            <option value="manager">Gerente</option>
            <option value="auditor">Auditor</option>
            <option value="org_admin">Administrador</option>
          </select>
        </label>
        <button
          className="rounded-lg bg-sky-500 px-4 py-2 font-medium text-slate-950 hover:bg-sky-400"
          type="submit"
        >
          Enviar invitación
        </button>
      </form>

      <section className="mt-12">
        <h2 className="text-xl font-semibold">Membresías</h2>
        <div className="mt-4 space-y-4">
          {memberships?.map((membership) => (
            <article
              className="rounded-xl border border-slate-800 bg-slate-900 p-5"
              key={membership.id}
            >
              <div className="flex flex-wrap items-start justify-between gap-3">
                <div>
                  <p className="font-mono text-xs text-slate-400">
                    {membership.user_id}
                  </p>
                  <p className="mt-1 text-sm">
                    {membership.role} · {membership.status}
                  </p>
                </div>
              </div>

              {membership.status !== "suspended" ? (
                <div className="mt-5 grid gap-4 lg:grid-cols-2">
                  <form
                    action={changeMemberRole}
                    className="space-y-3 rounded-lg border border-slate-800 p-4"
                  >
                    <input
                      name="membershipId"
                      type="hidden"
                      value={membership.id}
                    />
                    <select
                      className="w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
                      defaultValue={membership.role}
                      name="role"
                    >
                      <option value="collaborator">Colaborador</option>
                      <option value="approver">Aprobador</option>
                      <option value="manager">Gerente</option>
                      <option value="auditor">Auditor</option>
                      <option value="org_admin">Administrador</option>
                    </select>
                    <input
                      className="w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
                      minLength={5}
                      name="reason"
                      placeholder="Motivo del cambio"
                      required
                    />
                    <button
                      className="rounded-lg border border-sky-700 px-3 py-2 text-sm text-sky-200"
                      type="submit"
                    >
                      Cambiar rol
                    </button>
                  </form>

                  <form
                    action={suspendMember}
                    className="space-y-3 rounded-lg border border-slate-800 p-4"
                  >
                    <input
                      name="membershipId"
                      type="hidden"
                      value={membership.id}
                    />
                    <input
                      className="w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2"
                      minLength={5}
                      name="reason"
                      placeholder="Motivo de la suspensión"
                      required
                    />
                    <button
                      className="rounded-lg border border-rose-800 px-3 py-2 text-sm text-rose-200"
                      type="submit"
                    >
                      Suspender acceso
                    </button>
                  </form>
                </div>
              ) : null}
            </article>
          ))}
        </div>
      </section>
    </main>
  );
}
