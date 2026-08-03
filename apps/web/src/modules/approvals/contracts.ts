import { z } from "zod";

import { postgresUuidSchema } from "../../lib/contracts";

export const changeRequestStatusSchema = z.enum([
  "draft",
  "submitted",
  "in_review",
  "returned",
  "approved",
  "rejected",
  "conflict",
  "applied",
  "cancelled",
]);

export const approvalDecisionSchema = z.enum([
  "approved",
  "rejected",
  "returned",
]);

const reasonSchema = z.string().trim().min(5).max(500);
const optionalText = z.preprocess(
  (value) =>
    typeof value === "string" && value.trim() === "" ? undefined : value,
  z.string().trim().min(2).max(160).optional(),
);
const optionalDate = z.preprocess(
  (value) => (value === "" ? undefined : value),
  z
    .string()
    .regex(/^\d{4}-\d{2}-\d{2}$/)
    .optional(),
);
const optionalMoney = z.preprocess(
  (value) => (value === "" || value === null ? undefined : value),
  z.coerce.number().finite().min(0).max(1e15).optional(),
);

export const changePayloadSchema = z
  .object({
    budget: optionalMoney,
    campaignType: optionalText,
    endDate: optionalDate,
    name: optionalText,
    startDate: optionalDate,
  })
  .refine((value) => Object.values(value).some((item) => item !== undefined), {
    message: "Debes proponer al menos un cambio",
  });

export const createChangeRequestSchema = changePayloadSchema.and(
  z.object({
    campaignId: postgresUuidSchema,
    reason: reasonSchema,
  }),
);

export const reviseChangeRequestSchema = changePayloadSchema.and(
  z.object({
    changeRequestId: postgresUuidSchema,
    reason: reasonSchema,
  }),
);

export const requestIdentifierSchema = z.object({
  changeRequestId: postgresUuidSchema,
});

export const decideApprovalSchema = requestIdentifierSchema.extend({
  approvalStepId: postgresUuidSchema,
  decision: approvalDecisionSchema,
  reason: reasonSchema,
});

export const reassignApprovalSchema = requestIdentifierSchema.extend({
  approvalStepId: postgresUuidSchema,
  newApproverUserId: postgresUuidSchema,
  reason: reasonSchema,
});

export const applyChangeSchema = requestIdentifierSchema.extend({
  expectedVersion: z.coerce.number().int().positive(),
  idempotencyKey: postgresUuidSchema,
});

export function toDatabaseChanges(value: z.infer<typeof changePayloadSchema>) {
  return Object.fromEntries(
    [
      ["name", value.name],
      ["campaign_type", value.campaignType],
      ["start_date", value.startDate],
      ["end_date", value.endDate],
      ["budget", value.budget],
    ].filter((entry) => entry[1] !== undefined),
  );
}

export function approvalMutationError(
  code: string | undefined,
  message?: string,
) {
  if (message?.includes("mfa_required")) return "mfa_required";
  if (message?.includes("insufficient independent approvers")) {
    return "insufficient_approvers";
  }
  if (message?.includes("self_approval_forbidden")) return "self_approval";
  if (code === "40001") return "conflict";
  if (code === "42501") return "forbidden";
  if (code === "22023" || code === "23514") return "invalid_input";
  return "operation_failed";
}

export const changeFieldLabels: Record<string, string> = {
  budget: "Presupuesto",
  campaign_type: "Tipo de campaña",
  currency: "Moneda",
  end_date: "Fecha final",
  name: "Nombre",
  owner_user_id: "Responsable",
  start_date: "Fecha inicial",
};
