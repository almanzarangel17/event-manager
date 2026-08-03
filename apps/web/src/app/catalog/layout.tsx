import { redirect } from "next/navigation";

import { AppShell } from "@/components/app-shell";
import { requireCatalogContext } from "@/modules/catalog/service";
import { sessionNeedsMfa } from "@/modules/identity/admin-contracts";

export default async function CatalogLayout({
  children,
}: Readonly<{ children: React.ReactNode }>) {
  const context = await requireCatalogContext();

  if (sessionNeedsMfa(context.role, context.aal)) {
    redirect("/mfa?next=/catalog/companies");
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
