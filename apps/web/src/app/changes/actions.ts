"use server";

import { redirect } from "next/navigation";

import {
  applyChangeSchema,
  approvalMutationError,
  createChangeRequestSchema,
  decideApprovalSchema,
  reassignApprovalSchema,
  requestIdentifierSchema,
  reviseChangeRequestSchema,
  toDatabaseChanges,
} from "@/modules/approvals/contracts";
import { requireCampaignContext } from "@/modules/campaigns/service";

function changeInput(formData: FormData) {
  return {
    budget: formData.get("budget"),
    campaignType: formData.get("campaignType"),
    endDate: formData.get("endDate"),
    name: formData.get("name"),
    startDate: formData.get("startDate"),
  };
}

export async function createChangeRequest(formData: FormData) {
  const parsed = createChangeRequestSchema.safeParse({
    ...changeInput(formData),
    campaignId: formData.get("campaignId"),
    reason: formData.get("reason"),
  });
  if (!parsed.success) redirect("/changes?error=invalid_input");

  const { supabase } = await requireCampaignContext();
  const { data, error } = await supabase.rpc("create_change_request", {
    p_campaign_id: parsed.data.campaignId,
    p_changes: toDatabaseChanges(parsed.data),
    p_reason: parsed.data.reason,
  });
  if (error || !data) {
    redirect(
      `/campaigns/${parsed.data.campaignId}?error=${approvalMutationError(error?.code, error?.message)}`,
    );
  }
  redirect(`/changes/${data}?created=1`);
}

export async function reviseChangeRequest(formData: FormData) {
  const parsed = reviseChangeRequestSchema.safeParse({
    ...changeInput(formData),
    changeRequestId: formData.get("changeRequestId"),
    reason: formData.get("reason"),
  });
  if (!parsed.success) redirect("/changes?error=invalid_input");

  const { supabase } = await requireCampaignContext();
  const { error } = await supabase.rpc("revise_change_request", {
    p_change_request_id: parsed.data.changeRequestId,
    p_changes: toDatabaseChanges(parsed.data),
    p_reason: parsed.data.reason,
  });
  if (error) {
    redirect(
      `/changes/${parsed.data.changeRequestId}?error=${approvalMutationError(error.code, error.message)}`,
    );
  }
  redirect(`/changes/${parsed.data.changeRequestId}?revised=1`);
}

export async function submitChangeRequest(formData: FormData) {
  const parsed = requestIdentifierSchema.safeParse({
    changeRequestId: formData.get("changeRequestId"),
  });
  if (!parsed.success) redirect("/changes?error=invalid_input");

  const { supabase } = await requireCampaignContext();
  const { error } = await supabase.rpc("submit_change_request", {
    p_change_request_id: parsed.data.changeRequestId,
  });
  if (error) {
    redirect(
      `/changes/${parsed.data.changeRequestId}?error=${approvalMutationError(error.code, error.message)}`,
    );
  }
  redirect(`/changes/${parsed.data.changeRequestId}?submitted=1`);
}

export async function decideApproval(formData: FormData) {
  const parsed = decideApprovalSchema.safeParse({
    approvalStepId: formData.get("approvalStepId"),
    changeRequestId: formData.get("changeRequestId"),
    decision: formData.get("decision"),
    reason: formData.get("reason"),
  });
  if (!parsed.success) redirect("/changes?error=invalid_input");

  const context = await requireCampaignContext();
  if (context.aal !== "aal2") {
    redirect(`/mfa?next=/changes/${parsed.data.changeRequestId}`);
  }
  const { error } = await context.supabase.rpc("decide_approval_step", {
    p_approval_step_id: parsed.data.approvalStepId,
    p_decision: parsed.data.decision,
    p_reason: parsed.data.reason,
  });
  if (error) {
    redirect(
      `/changes/${parsed.data.changeRequestId}?error=${approvalMutationError(error.code, error.message)}`,
    );
  }
  redirect(`/changes/${parsed.data.changeRequestId}?decided=1`);
}

export async function reassignApproval(formData: FormData) {
  const parsed = reassignApprovalSchema.safeParse({
    approvalStepId: formData.get("approvalStepId"),
    changeRequestId: formData.get("changeRequestId"),
    newApproverUserId: formData.get("newApproverUserId"),
    reason: formData.get("reason"),
  });
  if (!parsed.success) redirect("/changes?error=invalid_input");

  const context = await requireCampaignContext();
  if (context.aal !== "aal2") {
    redirect(`/mfa?next=/changes/${parsed.data.changeRequestId}`);
  }
  const { error } = await context.supabase.rpc("reassign_approval_step", {
    p_approval_step_id: parsed.data.approvalStepId,
    p_new_approver_user_id: parsed.data.newApproverUserId,
    p_reason: parsed.data.reason,
  });
  if (error) {
    redirect(
      `/changes/${parsed.data.changeRequestId}?error=${approvalMutationError(error.code, error.message)}`,
    );
  }
  redirect(`/changes/${parsed.data.changeRequestId}?reassigned=1`);
}

export async function applyChangeRequest(formData: FormData) {
  const parsed = applyChangeSchema.safeParse({
    changeRequestId: formData.get("changeRequestId"),
    expectedVersion: formData.get("expectedVersion"),
    idempotencyKey: formData.get("idempotencyKey"),
  });
  if (!parsed.success) redirect("/changes?error=invalid_input");

  const { supabase } = await requireCampaignContext();
  const { data, error } = await supabase.rpc("apply_change_request", {
    p_change_request_id: parsed.data.changeRequestId,
    p_expected_campaign_version: parsed.data.expectedVersion,
    p_idempotency_key: parsed.data.idempotencyKey,
  });
  if (error) {
    redirect(
      `/changes/${parsed.data.changeRequestId}?error=${approvalMutationError(error.code, error.message)}`,
    );
  }
  const outcome =
    typeof data === "object" && data && "outcome" in data
      ? String(data.outcome)
      : "operation_failed";
  redirect(`/changes/${parsed.data.changeRequestId}?outcome=${outcome}`);
}
