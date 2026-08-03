import { redirect } from "next/navigation";

import { AppShell } from "@/components/app-shell";
import { createClient } from "@/infrastructure/supabase/server";
import { sessionNeedsMfa } from "@/modules/identity/admin-contracts";

export default async function AdminLayout({
  children,
}: Readonly<{ children: React.ReactNode }>) {
  const supabase = await createClient();
  const { data: claimsData } = await supabase.auth.getClaims();

  if (!claimsData?.claims?.sub) {
    redirect("/login?error=authentication_required");
  }

  const { data: memberships } = await supabase
    .from("memberships")
    .select("organization_id, role, organizations(name)")
    .eq("status", "active")
    .in("role", ["org_admin", "platform_admin"])
    .limit(1);
  const membership = memberships?.[0];

  if (!membership) {
    redirect("/dashboard?error=forbidden");
  }
  if (sessionNeedsMfa(membership.role, claimsData.claims.aal)) {
    redirect("/mfa?next=/admin/users");
  }

  const organization = membership.organizations as unknown as {
    name: string;
  } | null;

  return (
    <AppShell
      canManage
      organizationName={organization?.name ?? null}
      role={membership.role}
    >
      {children}
    </AppShell>
  );
}
