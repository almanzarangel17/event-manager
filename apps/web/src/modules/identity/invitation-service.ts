import "server-only";

import { createAdminClient } from "@/infrastructure/supabase/admin";
import { parseServerEnv } from "@/lib/env-server";
import type { OrganizationRole } from "@/modules/identity/admin-contracts";

type InvitationInput = {
  actorUserId: string;
  email: string;
  organizationId: string;
  role: OrganizationRole;
};

export async function inviteOrganizationMember(input: InvitationInput) {
  const env = parseServerEnv({
    NEXT_PUBLIC_SUPABASE_URL: process.env.NEXT_PUBLIC_SUPABASE_URL,
    NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY:
      process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY,
    SUPABASE_SERVICE_ROLE_KEY: process.env.SUPABASE_SERVICE_ROLE_KEY,
    APP_URL: process.env.APP_URL,
    RATE_LIMIT_STORE_URL: process.env.RATE_LIMIT_STORE_URL,
    RATE_LIMIT_STORE_TOKEN: process.env.RATE_LIMIT_STORE_TOKEN,
  });
  const admin = createAdminClient();
  const { data, error: inviteError } = await admin.auth.admin.inviteUserByEmail(
    input.email,
    {
      redirectTo: `${env.APP_URL}/auth/callback?next=/dashboard`,
    },
  );

  if (inviteError || !data.user) {
    throw new Error("invitation_failed");
  }

  const invitedUserId = data.user.id;
  const { error: membershipError } = await admin.rpc(
    "create_invited_membership",
    {
      p_actor_user_id: input.actorUserId,
      p_organization_id: input.organizationId,
      p_role: input.role,
      p_scope_all_companies: false,
      p_user_id: invitedUserId,
    },
  );

  if (membershipError) {
    await admin.auth.admin.deleteUser(invitedUserId);
    throw new Error("invitation_failed");
  }

  return { userId: invitedUserId };
}
