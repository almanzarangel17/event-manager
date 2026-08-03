import { describe, expect, it } from "vitest";

import {
  calculateCampaignKpis,
  createCampaignSchema,
  metricInputSchema,
} from "./contracts";

const validCampaign = {
  brandId: "a3000000-0000-0000-0000-000000000001",
  budget: "1250.50",
  campaignType: "Performance",
  companyId: "a2000000-0000-0000-0000-000000000001",
  currency: "dop",
  endDate: "2026-09-30",
  name: "  Campaña   principal ",
  ownerUserId: "10000000-0000-0000-0000-000000000001",
  platformIds: ["a4000000-0000-0000-0000-000000000001"],
  startDate: "2026-08-01",
};

describe("campaign contracts", () => {
  it("normalizes a valid campaign", () => {
    expect(createCampaignSchema.parse(validCampaign)).toMatchObject({
      budget: 1250.5,
      currency: "DOP",
      name: "Campaña principal",
    });
  });

  it("rejects reversed dates and negative budgets", () => {
    expect(
      createCampaignSchema.safeParse({
        ...validCampaign,
        budget: -1,
        endDate: "2026-07-01",
      }).success,
    ).toBe(false);
  });

  it("rejects internally inconsistent metric counts", () => {
    expect(
      metricInputSchema.safeParse({
        acquisitions: 5,
        asOfDate: "2026-08-07",
        campaignId: validCampaign.companyId,
        clicks: 20,
        conversions: 2,
        impressions: 10,
        leads: 30,
        periodEnd: "2026-08-07",
        periodStart: "2026-08-01",
        platformId: "",
        revenue: "",
        source: "Manual",
        spend: 10,
      }).success,
    ).toBe(false);
  });
});

describe("campaign KPI", () => {
  it("calculates transparent derived metrics", () => {
    expect(
      calculateCampaignKpis({
        acquisitions: 2,
        clicks: 100,
        impressions: 1000,
        leads: 10,
        revenue: 500,
        spend: 100,
      }),
    ).toEqual({ cpa: 50, cpl: 10, ctr: 10, roas: 5 });
  });

  it("returns unavailable values for missing denominators", () => {
    expect(
      calculateCampaignKpis({
        acquisitions: 0,
        clicks: 0,
        impressions: 0,
        leads: 0,
        revenue: null,
        spend: 0,
      }),
    ).toEqual({ cpa: null, cpl: null, ctr: null, roas: null });
  });
});
