import { z } from "zod";

export const MAX_IMPORT_ROWS = 200;
export const IMPORT_HEADERS = [
  "company_code",
  "brand_name",
  "name",
  "campaign_type",
  "start_date",
  "end_date",
  "currency",
  "budget",
  "owner_user_id",
  "platform_codes",
] as const;

export const campaignImportRowSchema = z
  .object({
    company_code: z.string().trim().min(1).max(40),
    brand_name: z.string().trim().max(160).default(""),
    name: z.string().trim().min(2).max(180),
    campaign_type: z.string().trim().min(2).max(80),
    start_date: z.iso.date(),
    end_date: z.iso.date(),
    currency: z
      .string()
      .trim()
      .regex(/^[A-Za-z]{3}$/)
      .transform((value) => value.toUpperCase()),
    budget: z.coerce.number().finite().nonnegative().max(999_999_999_999),
    owner_user_id: z.string().uuid(),
    platform_codes: z.string().trim().max(500).default(""),
  })
  .refine((row) => row.end_date >= row.start_date, {
    message: "end_date debe ser igual o posterior a start_date",
    path: ["end_date"],
  });

export type CampaignImportRow = z.infer<typeof campaignImportRowSchema>;
export type ImportRowResult = {
  errors: string[];
  rowNumber: number;
  row: CampaignImportRow | null;
};

export function parseCsv(source: string): string[][] {
  const rows: string[][] = [];
  let row: string[] = [];
  let cell = "";
  let quoted = false;

  for (let index = 0; index < source.length; index += 1) {
    const character = source[index];
    if (quoted && character === '"' && source[index + 1] === '"') {
      cell += '"';
      index += 1;
    } else if (character === '"') {
      quoted = !quoted;
    } else if (character === "," && !quoted) {
      row.push(cell);
      cell = "";
    } else if ((character === "\n" || character === "\r") && !quoted) {
      if (character === "\r" && source[index + 1] === "\n") index += 1;
      row.push(cell);
      if (row.some((value) => value.trim())) rows.push(row);
      row = [];
      cell = "";
    } else {
      cell += character;
    }
  }
  row.push(cell);
  if (row.some((value) => value.trim())) rows.push(row);
  return rows;
}

function cellText(value: unknown): string {
  if (value instanceof Date) return value.toISOString().slice(0, 10);
  return value == null ? "" : String(value).trim();
}

export function validateImportMatrix(matrix: unknown[][]): ImportRowResult[] {
  if (matrix.length < 2) return [];
  const headers =
    matrix[0]?.map((value) => cellText(value).toLowerCase()) ?? [];
  const missing = IMPORT_HEADERS.filter((header) => !headers.includes(header));
  if (missing.length) {
    return [
      {
        errors: [`Faltan columnas: ${missing.join(", ")}`],
        row: null,
        rowNumber: 1,
      },
    ];
  }

  return matrix.slice(1, MAX_IMPORT_ROWS + 1).map((values, index) => {
    const raw = Object.fromEntries(
      headers.map((header, column) => [header, cellText(values[column])]),
    );
    const parsed = campaignImportRowSchema.safeParse(raw);
    return parsed.success
      ? { errors: [], row: parsed.data, rowNumber: index + 2 }
      : {
          errors: parsed.error.issues.map(
            (issue) => `${issue.path.join(".")}: ${issue.message}`,
          ),
          row: null,
          rowNumber: index + 2,
        };
  });
}
