import "server-only";

import { redirect } from "next/navigation";

import { createClient } from "@/infrastructure/supabase/server";

export async function requireCatalogContext() {
  const supabase = await createClient();
  const { data: claimsData } = await supabase.auth.getClaims();

  if (!claimsData?.claims?.sub) {
    redirect("/login?error=authentication_required");
  }

  const { data: memberships } = await supabase
    .from("memberships")
    .select("organization_id, role, organizations(name, timezone)")
    .eq("status", "active")
    .limit(1);
  const membership = memberships?.[0];

  if (!membership) {
    redirect("/login?error=no_membership");
  }

  const organization = membership.organizations as unknown as {
    name: string;
    timezone: string;
  } | null;

  return {
    aal: claimsData.claims.aal,
    canManage: ["platform_admin", "org_admin", "manager"].includes(
      membership.role,
    ),
    organizationId: membership.organization_id,
    organizationName: organization?.name ?? null,
    organizationTimezone: organization?.timezone ?? "UTC",
    role: membership.role,
    supabase,
    userId: claimsData.claims.sub,
  };
}
