import { describe, expect, it } from "vitest";

import {
  detectAllowedMime,
  externalLinkSchema,
  normalizeHttpsUrl,
} from "./contracts";

describe("collaboration contracts", () => {
  it("normalizes HTTPS and removes fragments", () => {
    expect(normalizeHttpsUrl("HTTPS://Example.COM/a?q=1#secret")).toBe(
      "https://example.com/a?q=1",
    );
  });

  it("rejects dangerous and local link targets", () => {
    expect(() => normalizeHttpsUrl("javascript:alert(1)")).toThrow();
    expect(() => normalizeHttpsUrl("https://127.0.0.1/admin")).toThrow();
    expect(
      externalLinkSchema.safeParse({
        campaignId: "a0000000-0000-4000-8000-000000000001",
        changeRequestId: "",
        label: "Bad",
        url: "http://example.com",
      }).success,
    ).toBe(false);
  });

  it("detects allowed content from magic bytes", () => {
    expect(
      detectAllowedMime(
        new Uint8Array([0x25, 0x50, 0x44, 0x46, 0x2d, 0x31]),
        "brief.pdf",
        "application/pdf",
      ),
    ).toBe("application/pdf");
  });

  it("rejects declared and detected MIME mismatch", () => {
    expect(() =>
      detectAllowedMime(
        new TextEncoder().encode("plain text"),
        "fake.pdf",
        "application/pdf",
      ),
    ).toThrow("mime_mismatch");
  });
});
