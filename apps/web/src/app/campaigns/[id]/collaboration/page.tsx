import Link from "next/link";
import { notFound } from "next/navigation";

import {
  createComment,
  createExternalLink,
  createWorkTask,
  downloadCampaignFile,
  editComment,
  transitionWorkTask,
  uploadCampaignFile,
} from "@/app/collaboration/actions";
import { requireCampaignContext } from "@/modules/campaigns/service";

type PageProps = {
  params: Promise<{ id: string }>;
  searchParams: Promise<Record<string, string | string[] | undefined>>;
};

const analysisLabels: Record<string, string> = {
  clean: "Limpio y disponible",
  error: "Error de análisis",
  pending: "Pendiente de carga",
  quarantined: "En cuarentena",
  rejected: "Rechazado",
};

function bytes(value: number) {
  return new Intl.NumberFormat("es-DO", {
    maximumFractionDigits: 1,
    style: "unit",
    unit: value >= 1024 * 1024 ? "megabyte" : "kilobyte",
    unitDisplay: "short",
  }).format(value / (value >= 1024 * 1024 ? 1024 * 1024 : 1024));
}

export default async function CollaborationPage({
  params,
  searchParams,
}: PageProps) {
  const { id } = await params;
  const query = await searchParams;
  const context = await requireCampaignContext();
  const { data: campaign } = await context.supabase
    .from("campaigns")
    .select("id, organization_id, code, name, owner_user_id")
    .eq("id", id)
    .maybeSingle();
  if (!campaign) notFound();

  const [
    { data: tasks },
    { data: comments },
    { data: links },
    { data: files },
    { data: quota },
    { data: memberships },
    { data: profiles },
    { data: changeRequests },
  ] = await Promise.all([
    context.supabase
      .from("work_tasks")
      .select(
        "id, change_request_id, title, description, assignee_user_id, priority, status, due_at, completion_evidence, completed_at, created_by",
      )
      .eq("campaign_id", id)
      .order("created_at", { ascending: false })
      .limit(100),
    context.supabase
      .from("comments")
      .select(
        "id, change_request_id, parent_comment_id, current_body, current_version, created_by, created_at, edited_at",
      )
      .eq("campaign_id", id)
      .is("archived_at", null)
      .order("created_at")
      .limit(200),
    context.supabase
      .from("external_links")
      .select(
        "id, change_request_id, label, normalized_url, hostname, created_at",
      )
      .eq("campaign_id", id)
      .is("archived_at", null)
      .order("created_at", { ascending: false }),
    context.supabase
      .from("files")
      .select(
        "id, change_request_id, original_name, size_bytes, detected_mime_type, sha256, upload_status, analysis_status, analysis_details, uploaded_by, uploaded_at, created_at",
      )
      .eq("campaign_id", id)
      .order("created_at", { ascending: false }),
    context.supabase
      .from("campaign_file_quotas")
      .select("quota_bytes, used_bytes, reserved_bytes")
      .eq("campaign_id", id)
      .maybeSingle(),
    context.supabase
      .from("memberships")
      .select("user_id, role")
      .eq("organization_id", campaign.organization_id)
      .eq("status", "active"),
    context.supabase.from("profiles").select("id, full_name"),
    context.supabase
      .from("change_requests")
      .select("id, status, reason")
      .eq("campaign_id", id)
      .order("created_at", { ascending: false }),
  ]);
  const names = new Map(
    profiles?.map((profile) => [profile.id, profile.full_name]) ?? [],
  );
  const quotaBytes = Number(quota?.quota_bytes ?? 2 * 1024 * 1024 * 1024);
  const usedBytes = Number(quota?.used_bytes ?? 0);
  const reservedBytes = Number(quota?.reserved_bytes ?? 0);
  const message =
    query.file === "quarantined"
      ? "Archivo cargado y aislado. No podrá descargarse hasta que el análisis lo marque como limpio."
      : query.error === "file"
        ? "Archivo rechazado: verifica tamaño, extensión y contenido detectado."
        : query.error === "quota"
          ? "La campaña superó su cuota de almacenamiento."
          : query.error === "download"
            ? "El archivo no está limpio o ya no tienes permiso para descargarlo."
            : query.error
              ? "No se pudo completar la operación."
              : Object.keys(query).length
                ? "Operación registrada correctamente."
                : null;

  return (
    <main className="mx-auto max-w-7xl px-6 py-10">
      <Link className="text-sm text-sky-400" href={`/campaigns/${id}`}>
        ← Volver a la campaña
      </Link>
      <p className="mt-5 font-mono text-xs text-sky-400">{campaign.code}</p>
      <h1 className="mt-2 text-3xl font-semibold">Colaboración y archivos</h1>
      <p className="mt-2 text-slate-400">{campaign.name}</p>

      {message ? (
        <p
          className={`mt-6 rounded-lg border p-3 text-sm ${
            query.error
              ? "border-amber-800 bg-amber-950 text-amber-200"
              : "border-emerald-800 bg-emerald-950 text-emerald-200"
          }`}
        >
          {message}
        </p>
      ) : null}

      <section className="mt-10">
        <h2 className="text-xl font-semibold">Tareas</h2>
        <form
          action={createWorkTask}
          className="mt-4 grid gap-3 rounded-xl border border-slate-800 bg-slate-900 p-5 md:grid-cols-3"
        >
          <input name="campaignId" type="hidden" value={id} />
          <input
            className="rounded-lg bg-slate-950 px-3 py-2 md:col-span-2"
            name="title"
            placeholder="Título de la tarea"
            required
          />
          <select
            className="rounded-lg bg-slate-950 px-3 py-2"
            name="assigneeUserId"
          >
            {memberships?.map((membership) => (
              <option key={membership.user_id} value={membership.user_id}>
                {names.get(membership.user_id) ?? membership.user_id}
              </option>
            ))}
          </select>
          <textarea
            className="rounded-lg bg-slate-950 px-3 py-2 md:col-span-2"
            name="description"
            placeholder="Descripción opcional"
          />
          <select className="rounded-lg bg-slate-950 px-3 py-2" name="priority">
            <option value="normal">Prioridad normal</option>
            <option value="low">Baja</option>
            <option value="high">Alta</option>
            <option value="urgent">Urgente</option>
          </select>
          <input
            className="rounded-lg bg-slate-950 px-3 py-2"
            name="dueAt"
            type="datetime-local"
          />
          <select
            className="rounded-lg bg-slate-950 px-3 py-2"
            name="changeRequestId"
          >
            <option value="">Campaña general</option>
            {changeRequests?.map((request) => (
              <option key={request.id} value={request.id}>
                Solicitud {request.status}: {request.reason}
              </option>
            ))}
          </select>
          <button
            className="rounded-lg bg-sky-500 px-4 py-2 font-medium text-slate-950"
            type="submit"
          >
            Crear tarea
          </button>
        </form>

        <div className="mt-4 grid gap-3 lg:grid-cols-2">
          {tasks?.map((task) => (
            <article
              className="rounded-xl border border-slate-800 bg-slate-900 p-5"
              key={task.id}
            >
              <div className="flex justify-between gap-3">
                <div>
                  <h3 className="font-medium">{task.title}</h3>
                  <p className="mt-1 text-sm text-slate-400">
                    {names.get(task.assignee_user_id) ?? task.assignee_user_id}{" "}
                    · {task.priority}
                  </p>
                </div>
                <span className="text-sm">{task.status}</span>
              </div>
              {task.description ? (
                <p className="mt-3 text-sm">{task.description}</p>
              ) : null}
              {task.completion_evidence ? (
                <p className="mt-3 text-sm text-emerald-300">
                  Evidencia: {task.completion_evidence}
                </p>
              ) : null}
              <form
                action={transitionWorkTask}
                className="mt-4 grid gap-2 sm:grid-cols-[150px_1fr_auto]"
              >
                <input name="campaignId" type="hidden" value={id} />
                <input name="taskId" type="hidden" value={task.id} />
                <select
                  className="rounded-lg bg-slate-950 px-2 py-2"
                  defaultValue={task.status}
                  name="status"
                >
                  <option value="open">Abierta</option>
                  <option value="in_progress">En progreso</option>
                  <option value="blocked">Bloqueada</option>
                  <option value="completed">Completada</option>
                  <option value="cancelled">Cancelada</option>
                </select>
                <input
                  className="rounded-lg bg-slate-950 px-3 py-2"
                  name="completionEvidence"
                  placeholder="Evidencia al completar"
                />
                <button
                  className="rounded-lg border border-sky-700 px-3 py-2 text-sky-200"
                  type="submit"
                >
                  Actualizar
                </button>
              </form>
            </article>
          ))}
        </div>
      </section>

      <section className="mt-12">
        <h2 className="text-xl font-semibold">Comentarios contextuales</h2>
        <form
          action={createComment}
          className="mt-4 rounded-xl border border-slate-800 bg-slate-900 p-5"
        >
          <input name="campaignId" type="hidden" value={id} />
          <textarea
            className="min-h-24 w-full rounded-lg bg-slate-950 px-3 py-2"
            name="body"
            placeholder="Escribe un comentario"
            required
          />
          <div className="mt-3 flex flex-wrap gap-4">
            {memberships?.map((membership) => (
              <label
                className="flex items-center gap-2 text-sm"
                key={membership.user_id}
              >
                <input
                  name="mentionedUserIds"
                  type="checkbox"
                  value={membership.user_id}
                />
                Mencionar a{" "}
                {names.get(membership.user_id) ?? membership.user_id}
              </label>
            ))}
          </div>
          <div className="mt-4 flex gap-3">
            <select
              className="rounded-lg bg-slate-950 px-3 py-2"
              name="changeRequestId"
            >
              <option value="">Campaña general</option>
              {changeRequests?.map((request) => (
                <option key={request.id} value={request.id}>
                  Solicitud: {request.reason}
                </option>
              ))}
            </select>
            <button
              className="rounded-lg bg-sky-500 px-4 py-2 font-medium text-slate-950"
              type="submit"
            >
              Comentar
            </button>
          </div>
        </form>
        <div className="mt-4 space-y-3">
          {comments?.map((comment) => (
            <article
              className={`rounded-xl border border-slate-800 bg-slate-900 p-5 ${comment.parent_comment_id ? "ml-8" : ""}`}
              key={comment.id}
            >
              <p className="text-xs text-slate-400">
                {names.get(comment.created_by) ?? comment.created_by} · versión{" "}
                {comment.current_version} ·{" "}
                {new Date(comment.created_at).toLocaleString("es-DO")}
              </p>
              <p className="mt-3 whitespace-pre-wrap text-sm">
                {comment.current_body}
              </p>
              {comment.created_by === context.userId ? (
                <form action={editComment} className="mt-4 flex gap-2">
                  <input name="campaignId" type="hidden" value={id} />
                  <input name="commentId" type="hidden" value={comment.id} />
                  <input
                    className="min-w-0 flex-1 rounded-lg bg-slate-950 px-3 py-2 text-sm"
                    defaultValue={comment.current_body}
                    name="body"
                    required
                  />
                  <button
                    className="rounded-lg border border-slate-700 px-3 py-2 text-sm"
                    type="submit"
                  >
                    Editar
                  </button>
                </form>
              ) : null}
              <form action={createComment} className="mt-3 flex gap-2">
                <input name="campaignId" type="hidden" value={id} />
                <input
                  name="changeRequestId"
                  type="hidden"
                  value={comment.change_request_id ?? ""}
                />
                <input
                  name="parentCommentId"
                  type="hidden"
                  value={comment.id}
                />
                <input
                  className="min-w-0 flex-1 rounded-lg bg-slate-950 px-3 py-2 text-sm"
                  name="body"
                  placeholder="Responder"
                  required
                />
                <button
                  className="rounded-lg border border-slate-700 px-3 py-2 text-sm"
                  type="submit"
                >
                  Responder
                </button>
              </form>
            </article>
          ))}
        </div>
      </section>

      <section className="mt-12 grid gap-8 lg:grid-cols-2">
        <div>
          <h2 className="text-xl font-semibold">Enlaces HTTPS</h2>
          <form
            action={createExternalLink}
            className="mt-4 grid gap-3 rounded-xl border border-slate-800 bg-slate-900 p-5"
          >
            <input name="campaignId" type="hidden" value={id} />
            <input
              className="rounded-lg bg-slate-950 px-3 py-2"
              name="label"
              placeholder="Etiqueta"
              required
            />
            <input
              className="rounded-lg bg-slate-950 px-3 py-2"
              name="url"
              placeholder="https://ejemplo.com/recurso"
              required
              type="url"
            />
            <input name="changeRequestId" type="hidden" value="" />
            <button
              className="rounded-lg bg-sky-500 px-4 py-2 font-medium text-slate-950"
              type="submit"
            >
              Guardar enlace
            </button>
          </form>
          <ul className="mt-4 space-y-2">
            {links?.map((link) => (
              <li
                className="rounded-lg border border-slate-800 p-3"
                key={link.id}
              >
                <a
                  className="text-sky-300 underline"
                  href={link.normalized_url}
                  rel="noopener noreferrer"
                  target="_blank"
                >
                  {link.label}
                </a>
                <p className="mt-1 text-xs text-slate-400">{link.hostname}</p>
              </li>
            ))}
          </ul>
        </div>

        <div>
          <h2 className="text-xl font-semibold">Archivos privados</h2>
          <p className="mt-2 text-sm text-slate-400">
            Usado {bytes(usedBytes)} · reservado {bytes(reservedBytes)} · cuota{" "}
            {bytes(quotaBytes)}
          </p>
          <form
            action={uploadCampaignFile}
            className="mt-4 grid gap-3 rounded-xl border border-slate-800 bg-slate-900 p-5"
          >
            <input name="campaignId" type="hidden" value={id} />
            <input name="changeRequestId" type="hidden" value="" />
            <input
              accept=".pdf,.jpg,.jpeg,.png,.txt,.csv,.xlsx,.docx"
              className="rounded-lg bg-slate-950 px-3 py-2"
              name="file"
              required
              type="file"
            />
            <p className="text-xs text-slate-400">
              Máximo 25 MB. PDF, JPEG, PNG, TXT, CSV, XLSX o DOCX. Toda carga
              entra en cuarentena.
            </p>
            <button
              className="rounded-lg bg-sky-500 px-4 py-2 font-medium text-slate-950"
              type="submit"
            >
              Cargar y analizar
            </button>
          </form>
          <div className="mt-4 space-y-3">
            {files?.map((file) => (
              <article
                className="rounded-xl border border-slate-800 bg-slate-900 p-4"
                key={file.id}
              >
                <div className="flex items-start justify-between gap-3">
                  <div>
                    <p className="font-medium">{file.original_name}</p>
                    <p className="mt-1 text-xs text-slate-400">
                      {bytes(Number(file.size_bytes))} ·{" "}
                      {file.detected_mime_type} · SHA-256{" "}
                      {file.sha256.slice(0, 12)}…
                    </p>
                  </div>
                  <span className="text-xs">
                    {analysisLabels[file.analysis_status] ??
                      file.analysis_status}
                  </span>
                </div>
                {file.analysis_details ? (
                  <p className="mt-2 text-xs text-amber-300">
                    {file.analysis_details}
                  </p>
                ) : null}
                {file.analysis_status === "clean" ? (
                  <form action={downloadCampaignFile} className="mt-3">
                    <input name="campaignId" type="hidden" value={id} />
                    <input name="fileId" type="hidden" value={file.id} />
                    <button
                      className="rounded-lg border border-emerald-700 px-3 py-2 text-sm text-emerald-200"
                      type="submit"
                    >
                      Descargar (enlace de 60 s)
                    </button>
                  </form>
                ) : null}
              </article>
            ))}
          </div>
        </div>
      </section>
    </main>
  );
}
