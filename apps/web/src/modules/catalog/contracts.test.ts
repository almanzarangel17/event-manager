import { describe, expect, it } from "vitest";

import {
  archiveInputSchema,
  brandInputSchema,
  companyInputSchema,
  platformInputSchema,
} from "./contracts";

describe("catalog contracts", () => {
  it("normalizes names and empty logo URLs", () => {
    expect(
      companyInputSchema.parse({
        name: "  Compañía   de Prueba  ",
        logoUrl: "",
      }),
    ).toEqual({ name: "Compañía de Prueba", logoUrl: null });
  });

  it("requires a valid company for a brand", () => {
    expect(
      brandInputSchema.safeParse({
        companyId: "not-a-uuid",
        name: "Marca",
        logoUrl: null,
      }).success,
    ).toBe(false);
  });

  it("normalizes platform codes", () => {
    expect(
      platformInputSchema.parse({ code: " tik tok ads ", name: "TikTok Ads" }),
    ).toEqual({ code: "TIK-TOK-ADS", name: "TikTok Ads" });
  });

  it("parses archive intent explicitly", () => {
    expect(
      archiveInputSchema.parse({
        id: "a2000000-0000-0000-0000-000000000001",
        archived: "true",
      }).archived,
    ).toBe(true);
  });
});
