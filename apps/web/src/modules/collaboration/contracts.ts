import { z } from "zod";

import { postgresUuidSchema } from "../../lib/contracts";

const optionalUuidSchema = z.preprocess(
  (value) => (value === "" || value === null ? null : value),
  postgresUuidSchema.nullable(),
);
const optionalTextSchema = z.preprocess(
  (value) => (value === "" || value === null ? null : value),
  z.string().trim().max(2000).nullable(),
);

export const taskPrioritySchema = z.enum(["low", "normal", "high", "urgent"]);
export const taskStatusSchema = z.enum([
  "open",
  "in_progress",
  "blocked",
  "completed",
  "cancelled",
]);

export const createTaskSchema = z.object({
  assigneeUserId: postgresUuidSchema,
  campaignId: postgresUuidSchema,
  changeRequestId: optionalUuidSchema,
  description: optionalTextSchema,
  dueAt: z.preprocess(
    (value) => (value === "" || value === null ? null : value),
    z.string().datetime({ local: true }).nullable(),
  ),
  priority: taskPrioritySchema,
  title: z.string().trim().min(2).max(160),
});

export const transitionTaskSchema = z.object({
  campaignId: postgresUuidSchema,
  completionEvidence: optionalTextSchema,
  status: taskStatusSchema,
  taskId: postgresUuidSchema,
});

export const commentSchema = z.object({
  body: z.string().trim().min(1).max(5000),
  campaignId: postgresUuidSchema,
  changeRequestId: optionalUuidSchema,
  mentionedUserIds: z.array(postgresUuidSchema).max(20),
  parentCommentId: optionalUuidSchema,
});

export const editCommentSchema = z.object({
  body: z.string().trim().min(1).max(5000),
  campaignId: postgresUuidSchema,
  commentId: postgresUuidSchema,
  mentionedUserIds: z.array(postgresUuidSchema).max(20),
});

export const externalLinkSchema = z.object({
  campaignId: postgresUuidSchema,
  changeRequestId: optionalUuidSchema,
  label: z.string().trim().min(2).max(160),
  url: z
    .string()
    .trim()
    .max(2048)
    .refine((value) => {
      try {
        normalizeHttpsUrl(value);
        return true;
      } catch {
        return false;
      }
    })
    .transform(normalizeHttpsUrl),
});

export const fileActionSchema = z.object({
  campaignId: postgresUuidSchema,
  changeRequestId: optionalUuidSchema,
});

export const downloadFileSchema = z.object({
  campaignId: postgresUuidSchema,
  fileId: postgresUuidSchema,
});

const allowedMimeTypes = new Set([
  "application/pdf",
  "image/jpeg",
  "image/png",
  "text/plain",
  "text/csv",
  "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
  "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
]);

export function normalizeHttpsUrl(input: string) {
  let parsed: URL;
  try {
    parsed = new URL(input);
  } catch {
    throw new Error("invalid_url");
  }
  if (parsed.protocol !== "https:" || parsed.username || parsed.password) {
    throw new Error("https_required");
  }
  const hostname = parsed.hostname.toLowerCase();
  const blocked =
    hostname === "localhost" ||
    hostname === "0.0.0.0" ||
    hostname === "::1" ||
    /^127\./.test(hostname) ||
    /^10\./.test(hostname) ||
    /^192\.168\./.test(hostname) ||
    /^169\.254\./.test(hostname) ||
    /^172\.(1[6-9]|2\d|3[01])\./.test(hostname);
  if (blocked) throw new Error("private_host");
  parsed.protocol = "https:";
  parsed.hostname = hostname;
  parsed.hash = "";
  return parsed.toString();
}

function startsWith(bytes: Uint8Array, signature: number[]) {
  return signature.every((value, index) => bytes[index] === value);
}

export function detectAllowedMime(
  bytes: Uint8Array,
  originalName: string,
  declaredMime: string,
) {
  let detected: string | null = null;
  if (startsWith(bytes, [0x25, 0x50, 0x44, 0x46, 0x2d])) {
    detected = "application/pdf";
  } else if (startsWith(bytes, [0xff, 0xd8, 0xff])) {
    detected = "image/jpeg";
  } else if (
    startsWith(bytes, [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])
  ) {
    detected = "image/png";
  } else if (startsWith(bytes, [0x50, 0x4b, 0x03, 0x04])) {
    const zipNames = new TextDecoder("latin1").decode(bytes);
    if (zipNames.includes("word/")) {
      detected =
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document";
    } else if (zipNames.includes("xl/")) {
      detected =
        "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";
    }
  } else if (!bytes.includes(0)) {
    try {
      new TextDecoder("utf-8", { fatal: true }).decode(bytes);
      detected =
        originalName.toLowerCase().endsWith(".csv") &&
        declaredMime === "text/csv"
          ? "text/csv"
          : "text/plain";
    } catch {
      detected = null;
    }
  }

  if (
    !detected ||
    !allowedMimeTypes.has(detected) ||
    declaredMime !== detected
  ) {
    throw new Error("mime_mismatch");
  }
  return detected;
}

export function collaborationMutationError(
  code: string | undefined,
  message?: string,
) {
  if (message?.includes("quota exceeded") || code === "54000") return "quota";
  if (message?.includes("MIME") || message?.includes("25 MB")) return "file";
  if (message?.includes("HTTPS") || message?.includes("link")) return "link";
  if (code === "42501") return "forbidden";
  if (code === "22023" || code === "23514") return "invalid_input";
  return "operation_failed";
}
