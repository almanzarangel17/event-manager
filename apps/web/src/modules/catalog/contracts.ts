import { z } from "zod";

import { postgresUuidSchema } from "../../lib/contracts";

export const catalogIdSchema = postgresUuidSchema;

export const catalogNameSchema = z
  .string()
  .trim()
  .min(2)
  .max(120)
  .transform((value) => value.replace(/\s+/g, " "));

export const optionalLogoUrlSchema = z.preprocess(
  (value) => (typeof value === "string" && value.trim() === "" ? null : value),
  z.url().max(2048).nullable(),
);

export const companyInputSchema = z.object({
  name: catalogNameSchema,
  logoUrl: optionalLogoUrlSchema,
});

export const brandInputSchema = companyInputSchema.extend({
  companyId: catalogIdSchema,
});

export const platformInputSchema = z.object({
  code: z
    .string()
    .trim()
    .min(2)
    .max(24)
    .transform((value) => value.toUpperCase().replace(/[^A-Z0-9]+/g, "-")),
  name: catalogNameSchema,
});

export const archiveInputSchema = z.object({
  id: catalogIdSchema,
  archived: z.enum(["true", "false"]).transform((value) => value === "true"),
});
