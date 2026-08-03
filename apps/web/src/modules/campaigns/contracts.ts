import { z } from "zod";

import { postgresUuidSchema } from "../../lib/contracts";

const isoDateSchema = z
  .string()
  .regex(/^\d{4}-\d{2}-\d{2}$/)
  .refine((value) => !Number.isNaN(Date.parse(`${value}T00:00:00Z`)));

const nonnegativeMoneySchema = z.coerce.number().finite().min(0).max(1e15);
const nonnegativeIntegerSchema = z.coerce
  .number()
  .int()
  .min(0)
  .max(Number.MAX_SAFE_INTEGER);

export const campaignStatusSchema = z.enum([
  "draft",
  "pending_approval",
  "approved",
  "scheduled",
  "active",
  "paused",
  "completed",
  "cancelled",
  "archived",
]);

const campaignFieldsSchema = z.object({
  brandId: postgresUuidSchema,
  budget: nonnegativeMoneySchema,
  campaignType: z.string().trim().min(2).max(80),
  currency: z
    .string()
    .trim()
    .toUpperCase()
    .regex(/^[A-Z]{3}$/),
  endDate: isoDateSchema,
  name: z
    .string()
    .trim()
    .min(2)
    .max(160)
    .transform((value) => value.replace(/\s+/g, " ")),
  ownerUserId: postgresUuidSchema,
  platformIds: z.array(postgresUuidSchema).max(20),
  startDate: isoDateSchema,
});

export const createCampaignSchema = campaignFieldsSchema
  .extend({ companyId: postgresUuidSchema })
  .refine((value) => value.endDate >= value.startDate, {
    message: "La fecha final no puede preceder a la inicial",
    path: ["endDate"],
  });

export const updateCampaignSchema = campaignFieldsSchema
  .extend({
    campaignId: postgresUuidSchema,
    expectedVersion: z.coerce.number().int().positive(),
  })
  .refine((value) => value.endDate >= value.startDate, {
    message: "La fecha final no puede preceder a la inicial",
    path: ["endDate"],
  });

export const transitionCampaignSchema = z.object({
  campaignId: postgresUuidSchema,
  expectedVersion: z.coerce.number().int().positive(),
  reason: z.string().trim().min(5).max(500),
  target: campaignStatusSchema,
});

export const metricInputSchema = z
  .object({
    acquisitions: nonnegativeIntegerSchema,
    asOfDate: isoDateSchema,
    campaignId: postgresUuidSchema,
    clicks: nonnegativeIntegerSchema,
    conversions: nonnegativeIntegerSchema,
    impressions: nonnegativeIntegerSchema,
    leads: nonnegativeIntegerSchema,
    periodEnd: isoDateSchema,
    periodStart: isoDateSchema,
    platformId: z.preprocess(
      (value) => (value === "" ? null : value),
      postgresUuidSchema.nullable(),
    ),
    revenue: z.preprocess(
      (value) => (value === "" || value === null ? null : value),
      nonnegativeMoneySchema.nullable(),
    ),
    source: z.string().trim().min(2).max(160),
    spend: nonnegativeMoneySchema,
  })
  .refine((value) => value.periodEnd >= value.periodStart, {
    message: "Periodo inválido",
    path: ["periodEnd"],
  })
  .refine((value) => value.asOfDate >= value.periodEnd, {
    message: "Fecha de corte inválida",
    path: ["asOfDate"],
  })
  .refine((value) => value.clicks <= value.impressions, {
    message: "Los clics no pueden superar las impresiones",
    path: ["clicks"],
  })
  .refine((value) => value.leads <= value.clicks, {
    message: "Los leads no pueden superar los clics",
    path: ["leads"],
  })
  .refine((value) => value.acquisitions <= value.conversions, {
    message: "Las adquisiciones no pueden superar las conversiones",
    path: ["acquisitions"],
  });

type KpiInput = {
  acquisitions: number;
  clicks: number;
  impressions: number;
  leads: number;
  revenue: number | null;
  spend: number;
};

export function calculateCampaignKpis(input: KpiInput) {
  return {
    cpa: input.acquisitions > 0 ? input.spend / input.acquisitions : null,
    cpl: input.leads > 0 ? input.spend / input.leads : null,
    ctr:
      input.impressions > 0 ? (input.clicks / input.impressions) * 100 : null,
    roas:
      input.spend > 0 && input.revenue !== null
        ? input.revenue / input.spend
        : null,
  };
}
