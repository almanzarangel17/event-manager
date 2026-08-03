"use server";

import { createHash } from "node:crypto";

import { redirect } from "next/navigation";
import { headers } from "next/headers";

import {
  collaborationMutationError,
  commentSchema,
  createTaskSchema,
  detectAllowedMime,
  downloadFileSchema,
  editCommentSchema,
  externalLinkSchema,
  fileActionSchema,
  transitionTaskSchema,
} from "@/modules/collaboration/contracts";
import { requireCampaignContext } from "@/modules/campaigns/service";
import { consumeRateLimit } from "@/modules/security/rate-limit";
import { requestId } from "@/modules/security/request-context";

function returnPath(campaignId: string, code: string) {
  return `/campaigns/${campaignId}/collaboration?${code}`;
}

export async function createWorkTask(formData: FormData) {
  const parsed = createTaskSchema.safeParse({
    assigneeUserId: formData.get("assigneeUserId"),
    campaignId: formData.get("campaignId"),
    changeRequestId: formData.get("changeRequestId"),
    description: formData.get("description"),
    dueAt: formData.get("dueAt"),
    priority: formData.get("priority"),
    title: formData.get("title"),
  });
  if (!parsed.success) redirect("/campaigns?error=invalid_input");
  const { supabase } = await requireCampaignContext();
  const { error } = await supabase.rpc("create_work_task", {
    p_assignee_user_id: parsed.data.assigneeUserId,
    p_campaign_id: parsed.data.campaignId,
    p_change_request_id: parsed.data.changeRequestId,
    p_description: parsed.data.description,
    p_due_at: parsed.data.dueAt,
    p_priority: parsed.data.priority,
    p_title: parsed.data.title,
  });
  if (error) {
    redirect(
      returnPath(
        parsed.data.campaignId,
        `error=${collaborationMutationError(error.code, error.message)}`,
      ),
    );
  }
  redirect(returnPath(parsed.data.campaignId, "task=created"));
}

export async function transitionWorkTask(formData: FormData) {
  const parsed = transitionTaskSchema.safeParse({
    campaignId: formData.get("campaignId"),
    completionEvidence: formData.get("completionEvidence"),
    status: formData.get("status"),
    taskId: formData.get("taskId"),
  });
  if (!parsed.success) redirect("/campaigns?error=invalid_input");
  const { supabase } = await requireCampaignContext();
  const { error } = await supabase.rpc("transition_work_task", {
    p_completion_evidence: parsed.data.completionEvidence,
    p_status: parsed.data.status,
    p_task_id: parsed.data.taskId,
  });
  if (error) {
    redirect(
      returnPath(
        parsed.data.campaignId,
        `error=${collaborationMutationError(error.code, error.message)}`,
      ),
    );
  }
  redirect(returnPath(parsed.data.campaignId, "task=updated"));
}

export async function createComment(formData: FormData) {
  const parsed = commentSchema.safeParse({
    body: formData.get("body"),
    campaignId: formData.get("campaignId"),
    changeRequestId: formData.get("changeRequestId"),
    mentionedUserIds: formData.getAll("mentionedUserIds"),
    parentCommentId: formData.get("parentCommentId"),
  });
  if (!parsed.success) redirect("/campaigns?error=invalid_input");
  const { supabase } = await requireCampaignContext();
  const { error } = await supabase.rpc("create_comment", {
    p_body: parsed.data.body,
    p_campaign_id: parsed.data.campaignId,
    p_change_request_id: parsed.data.changeRequestId,
    p_mentioned_user_ids: parsed.data.mentionedUserIds,
    p_parent_comment_id: parsed.data.parentCommentId,
  });
  if (error) {
    redirect(
      returnPath(
        parsed.data.campaignId,
        `error=${collaborationMutationError(error.code, error.message)}`,
      ),
    );
  }
  redirect(returnPath(parsed.data.campaignId, "comment=created"));
}

export async function editComment(formData: FormData) {
  const parsed = editCommentSchema.safeParse({
    body: formData.get("body"),
    campaignId: formData.get("campaignId"),
    commentId: formData.get("commentId"),
    mentionedUserIds: formData.getAll("mentionedUserIds"),
  });
  if (!parsed.success) redirect("/campaigns?error=invalid_input");
  const { supabase } = await requireCampaignContext();
  const { error } = await supabase.rpc("edit_comment", {
    p_body: parsed.data.body,
    p_comment_id: parsed.data.commentId,
    p_mentioned_user_ids: parsed.data.mentionedUserIds,
  });
  if (error) {
    redirect(
      returnPath(
        parsed.data.campaignId,
        `error=${collaborationMutationError(error.code, error.message)}`,
      ),
    );
  }
  redirect(returnPath(parsed.data.campaignId, "comment=edited"));
}

export async function createExternalLink(formData: FormData) {
  const parsed = externalLinkSchema.safeParse({
    campaignId: formData.get("campaignId"),
    changeRequestId: formData.get("changeRequestId"),
    label: formData.get("label"),
    url: formData.get("url"),
  });
  if (!parsed.success) redirect("/campaigns?error=invalid_input");
  const { supabase } = await requireCampaignContext();
  const { error } = await supabase.rpc("create_external_link", {
    p_campaign_id: parsed.data.campaignId,
    p_change_request_id: parsed.data.changeRequestId,
    p_label: parsed.data.label,
    p_url: parsed.data.url,
  });
  if (error) {
    redirect(
      returnPath(
        parsed.data.campaignId,
        `error=${collaborationMutationError(error.code, error.message)}`,
      ),
    );
  }
  redirect(returnPath(parsed.data.campaignId, "link=created"));
}

export async function uploadCampaignFile(formData: FormData) {
  const parsed = fileActionSchema.safeParse({
    campaignId: formData.get("campaignId"),
    changeRequestId: formData.get("changeRequestId"),
  });
  const file = formData.get("file");
  if (!parsed.success || !(file instanceof File)) {
    redirect("/campaigns?error=invalid_input");
  }
  if (file.size <= 0 || file.size > 25 * 1024 * 1024) {
    redirect(returnPath(parsed.data.campaignId, "error=file"));
  }

  const bytes = new Uint8Array(await file.arrayBuffer());
  let detectedMime: string;
  try {
    detectedMime = detectAllowedMime(bytes, file.name, file.type.toLowerCase());
  } catch {
    redirect(returnPath(parsed.data.campaignId, "error=file"));
  }
  const sha256 = createHash("sha256").update(bytes).digest("hex");
  const context = await requireCampaignContext();
  const headerStore = await headers();
  const currentRequestId = requestId(headerStore.get("x-request-id"));
  const [fileLimit, byteLimit] = await Promise.all([
    consumeRateLimit({
      identifier: context.userId,
      operation: "upload.file_count",
      requestId: currentRequestId,
      scope: "identity",
    }),
    consumeRateLimit({
      cost: file.size,
      identifier: context.userId,
      operation: "upload.bytes",
      requestId: currentRequestId,
      scope: "identity",
    }),
  ]);
  if (!fileLimit.allowed || !byteLimit.allowed) {
    redirect(returnPath(parsed.data.campaignId, "error=rate_limited"));
  }
  const { supabase } = context;
  const { data: reservation, error: reserveError } = await supabase.rpc(
    "reserve_file_upload",
    {
      p_campaign_id: parsed.data.campaignId,
      p_change_request_id: parsed.data.changeRequestId,
      p_declared_mime_type: file.type.toLowerCase(),
      p_detected_mime_type: detectedMime,
      p_original_name: file.name.replaceAll("\\", "/").split("/").pop(),
      p_sha256: sha256,
      p_size_bytes: file.size,
    },
  );
  if (
    reserveError ||
    !reservation ||
    typeof reservation !== "object" ||
    !("file_id" in reservation) ||
    !("path" in reservation)
  ) {
    redirect(
      returnPath(
        parsed.data.campaignId,
        `error=${collaborationMutationError(
          reserveError?.code,
          reserveError?.message,
        )}`,
      ),
    );
  }
  const fileId = String(reservation.file_id);
  const storagePath = String(reservation.path);
  const { error: uploadError } = await supabase.storage
    .from("campaign-files")
    .upload(storagePath, bytes, {
      cacheControl: "0",
      contentType: detectedMime,
      upsert: false,
    });
  const { error: finalizeError } = await supabase.rpc("finalize_file_upload", {
    p_file_id: fileId,
    p_succeeded: !uploadError,
  });
  if (uploadError || finalizeError) {
    redirect(returnPath(parsed.data.campaignId, "error=file"));
  }
  redirect(returnPath(parsed.data.campaignId, "file=quarantined"));
}

export async function downloadCampaignFile(formData: FormData) {
  const parsed = downloadFileSchema.safeParse({
    campaignId: formData.get("campaignId"),
    fileId: formData.get("fileId"),
  });
  if (!parsed.success) redirect("/campaigns?error=invalid_input");
  const { supabase } = await requireCampaignContext();
  const { data: authorization, error } = await supabase.rpc(
    "authorize_file_download",
    { p_file_id: parsed.data.fileId },
  );
  if (
    error ||
    !authorization ||
    typeof authorization !== "object" ||
    !("path" in authorization) ||
    !("download_name" in authorization)
  ) {
    redirect(returnPath(parsed.data.campaignId, "error=download"));
  }
  const { data, error: signError } = await supabase.storage
    .from("campaign-files")
    .createSignedUrl(String(authorization.path), 60, {
      download: String(authorization.download_name),
    });
  if (signError || !data?.signedUrl) {
    redirect(returnPath(parsed.data.campaignId, "error=download"));
  }
  redirect(data.signedUrl);
}
