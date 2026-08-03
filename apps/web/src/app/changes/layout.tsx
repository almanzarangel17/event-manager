import { redirect } from "next/navigation";

import { AppShell } from "@/components/app-shell";
import { requireCampaignContext } from "@/modules/campaigns/service";
import { sessionNeedsMfa } from "@/modules/identity/admin-contracts";

export default async function ChangesLayout({
  children,
}: Readonly<{ children: React.ReactNode }>) {
  const context = await requireCampaignContext();

  if (sessionNeedsMfa(context.role, context.aal)) {
    redirect("/mfa?next=/changes");
  }

  return (
    <AppShell
      canManage={context.canManage}
      organizationName={context.organizationName}
      role={context.role}
    >
      {children}
    </AppShell>
  );
}
