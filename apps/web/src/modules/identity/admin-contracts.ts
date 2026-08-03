import { z } from "zod";

import { emailSchema } from "./auth-contracts";

export const organizationRoleSchema = z.enum([
  "org_admin",
  "manager",
  "approver",
  "collaborator",
  "auditor",
]);

export const invitationSchema = z.object({
  email: emailSchema,
  role: organizationRoleSchema,
});

export type OrganizationRole = z.infer<typeof organizationRoleSchema>;

const privilegedRoles = new Set<OrganizationRole>([
  "org_admin",
  "manager",
  "approver",
]);

export function roleRequiresMfa(role: string): boolean {
  return privilegedRoles.has(role as OrganizationRole);
}

export function sessionNeedsMfa(role: string, aal: unknown): boolean {
  return roleRequiresMfa(role) && aal !== "aal2";
}
