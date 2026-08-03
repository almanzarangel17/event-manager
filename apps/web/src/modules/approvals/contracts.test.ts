import { describe, expect, it } from "vitest";

import {
  applyChangeSchema,
  approvalMutationError,
  createChangeRequestSchema,
  decideApprovalSchema,
  toDatabaseChanges,
} from "./contracts";

describe("approval contracts", () => {
  it("requires at least one proposed value", () => {
    expect(
      createChangeRequestSchema.safeParse({
        budget: "",
        campaignId: "a0000000-0000-4000-8000-000000000001",
        campaignType: "",
        endDate: "",
        name: "",
        reason: "A valid business reason",
        startDate: "",
      }).success,
    ).toBe(false);
  });

  it("maps form names to database fields and keeps zero budget", () => {
    expect(
      toDatabaseChanges({
        budget: 0,
        campaignType: "Awareness",
        endDate: undefined,
        name: undefined,
        startDate: undefined,
      }),
    ).toEqual({ budget: 0, campaign_type: "Awareness" });
  });

  it("only accepts terminal reviewer decisions", () => {
    expect(
      decideApprovalSchema.safeParse({
        approvalStepId: "a0000000-0000-4000-8000-000000000001",
        changeRequestId: "b0000000-0000-4000-8000-000000000001",
        decision: "reassigned",
        reason: "Reassign this request",
      }).success,
    ).toBe(false);
  });

  it("exposes stable public errors", () => {
    expect(
      approvalMutationError("55000", "insufficient independent approvers"),
    ).toBe("insufficient_approvers");
    expect(approvalMutationError("42501", "mfa_required")).toBe("mfa_required");
  });

  it("requires a client-stable idempotency key when applying", () => {
    const base = {
      changeRequestId: "b0000000-0000-4000-8000-000000000001",
      expectedVersion: 2,
    };
    expect(applyChangeSchema.safeParse(base).success).toBe(false);
    expect(
      applyChangeSchema.safeParse({
        ...base,
        idempotencyKey: "c0000000-0000-4000-8000-000000000001",
      }).success,
    ).toBe(true);
  });
});
