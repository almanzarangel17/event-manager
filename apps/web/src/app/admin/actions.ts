"use server";

import { redirect } from "next/navigation";
import { headers } from "next/headers";
import { z } from "zod";

import { createClient } from "@/infrastructure/supabase/server";
import { postgresUuidSchema } from "@/lib/contracts";
import { invitationSchema } from "@/modules/identity/admin-contracts";
import { inviteOrganizationMember } from "@/modules/identity/invitation-service";
import { consumeRateLimit } from "@/modules/security/rate-limit";
import { requestId } from "@/modules/security/request-context";

const membershipMutationSchema = z.object({
  membershipId: postgresUuidSchema,
  reason: z.string().trim().min(5).max(500),
});

const roleMutationSchema = membershipMutationSchema.extend({
  role: invitationSchema.shape.role,
});

async function requireMfaSession() {
  const supabase = await createClient();
  const { data } = await supabase.auth.getClaims();

  if (!data?.claims?.sub || data.claims.aal !== "aal2") {
    redirect("/mfa?next=/admin/users");
  }

  return { actorUserId: data.claims.sub, supabase };
}

export async function inviteMember(formData: FormData) {
  const parsed = invitationSchema.safeParse({
    email: formData.get("email"),
    role: formData.get("role"),
  });

  if (!parsed.success) {
    redirect("/admin/users?error=invalid_input");
  }

  const { actorUserId, supabase } = await requireMfaSession();

  const { data: memberships } = await supabase
    .from("memberships")
    .select("organization_id, role")
    .eq("status", "active")
    .in("role", ["org_admin", "platform_admin"])
    .limit(1);
  const membership = memberships?.[0];

  if (!membership) {
    redirect("/dashboard?error=forbidden");
  }

  const headerStore = await headers();
  const limit = await consumeRateLimit({
    identifier: actorUserId,
    operation: "invitation.create",
    requestId: requestId(headerStore.get("x-request-id")),
    scope: "identity",
  });
  if (!limit.allowed) {
    redirect("/admin/users?error=rate_limited");
  }

  try {
    await inviteOrganizationMember({
      actorUserId,
      email: parsed.data.email,
      organizationId: membership.organization_id,
      role: parsed.data.role,
    });
  } catch {
    redirect("/admin/users?error=invitation_failed");
  }

  redirect("/admin/users?invited=1");
}

export async function changeMemberRole(formData: FormData) {
  const parsed = roleMutationSchema.safeParse({
    membershipId: formData.get("membershipId"),
    reason: formData.get("reason"),
    role: formData.get("role"),
  });

  if (!parsed.success) {
    redirect("/admin/users?error=invalid_input");
  }

  const { supabase } = await requireMfaSession();
  const { error } = await supabase.rpc("change_membership_role", {
    p_membership_id: parsed.data.membershipId,
    p_new_role: parsed.data.role,
    p_reason: parsed.data.reason,
  });

  if (error) {
    redirect("/admin/users?error=role_change_failed");
  }

  redirect("/admin/users?updated=1");
}

export async function suspendMember(formData: FormData) {
  const parsed = membershipMutationSchema.safeParse({
    membershipId: formData.get("membershipId"),
    reason: formData.get("reason"),
  });

  if (!parsed.success) {
    redirect("/admin/users?error=invalid_input");
  }

  const { supabase } = await requireMfaSession();
  const { error } = await supabase.rpc("suspend_membership", {
    p_membership_id: parsed.data.membershipId,
    p_reason: parsed.data.reason,
  });

  if (error) {
    redirect("/admin/users?error=suspension_failed");
  }

  redirect("/admin/users?suspended=1");
}
