"use server";

import { readSheet } from "read-excel-file/node";
import { z } from "zod";

import { requireCampaignContext } from "@/modules/campaigns/service";
import {
  campaignImportRowSchema,
  parseCsv,
  validateImportMatrix,
  type CampaignImportRow,
  type ImportRowResult,
} from "@/modules/importing/campaign-import";

export type ImportState = {
  imported: number;
  message: string;
  results: ImportRowResult[];
  rows: CampaignImportRow[];
};

export async function previewCampaignImport(
  _previous: ImportState,
  formData: FormData,
): Promise<ImportState> {
  const file = formData.get("file");
  if (
    !(file instanceof File) ||
    file.size <= 0 ||
    file.size > 2 * 1024 * 1024
  ) {
    return {
      imported: 0,
      message: "Selecciona un CSV o XLSX de hasta 2 MiB.",
      results: [],
      rows: [],
    };
  }

  const extension = file.name.split(".").pop()?.toLowerCase();
  let matrix: unknown[][];
  try {
    if (extension === "csv") {
      matrix = parseCsv(await file.text());
    } else if (extension === "xlsx") {
      matrix = await readSheet(Buffer.from(await file.arrayBuffer()));
    } else {
      throw new Error("unsupported");
    }
  } catch {
    return {
      imported: 0,
      message: "No se pudo leer el archivo. Usa CSV UTF-8 o XLSX válido.",
      results: [],
      rows: [],
    };
  }

  const results = validateImportMatrix(matrix);
  const rows = results.flatMap((result) => (result.row ? [result.row] : []));
  return {
    imported: 0,
    message: results.some((result) => result.errors.length)
      ? "La vista previa contiene errores; solo se importarán filas válidas."
      : "Vista previa validada. Confirma para crear las campañas.",
    results,
    rows,
  };
}

export async function commitCampaignImport(
  _previous: ImportState,
  formData: FormData,
): Promise<ImportState> {
  const payload = formData.get("payload");
  let rows: CampaignImportRow[];
  try {
    rows = z
      .array(campaignImportRowSchema)
      .max(200)
      .parse(JSON.parse(String(payload)));
  } catch {
    return {
      imported: 0,
      message: "La vista previa expiró o fue modificada.",
      results: [],
      rows: [],
    };
  }

  const context = await requireCampaignContext();
  const companyCodes = [...new Set(rows.map((row) => row.company_code))];
  const platformCodes = [
    ...new Set(
      rows.flatMap((row) =>
        row.platform_codes
          .split("|")
          .map((code) => code.trim())
          .filter(Boolean),
      ),
    ),
  ];
  const [{ data: companies }, { data: brands }, { data: platforms }] =
    await Promise.all([
      context.supabase
        .from("companies")
        .select("id, code")
        .in("code", companyCodes)
        .eq("status", "active")
        .limit(200),
      context.supabase
        .from("brands")
        .select("id, company_id, name")
        .eq("status", "active")
        .limit(200),
      context.supabase
        .from("platforms")
        .select("id, code")
        .in("code", platformCodes.length ? platformCodes : ["__none__"])
        .eq("status", "active")
        .limit(200),
    ]);
  const companyByCode = new Map(
    companies?.map((company) => [company.code.toUpperCase(), company]) ?? [],
  );
  const platformByCode = new Map(
    platforms?.map((platform) => [platform.code.toUpperCase(), platform.id]) ??
      [],
  );

  let imported = 0;
  const results: ImportRowResult[] = [];
  for (const [index, row] of rows.entries()) {
    const errors: string[] = [];
    const company = companyByCode.get(row.company_code.toUpperCase());
    const brand = row.brand_name
      ? brands?.find(
          (candidate) =>
            candidate.company_id === company?.id &&
            candidate.name.toLowerCase() === row.brand_name.toLowerCase(),
        )
      : null;
    const requestedPlatforms = row.platform_codes
      .split("|")
      .map((code) => code.trim().toUpperCase())
      .filter(Boolean);
    const platformIds = requestedPlatforms.flatMap((code) => {
      const id = platformByCode.get(code);
      if (!id) errors.push(`platform_codes: no existe ${code}`);
      return id ? [id] : [];
    });
    if (!company) errors.push(`company_code: no existe ${row.company_code}`);
    if (row.brand_name && !brand) {
      errors.push(`brand_name: no existe ${row.brand_name} en la empresa`);
    }

    if (!errors.length && company) {
      const { error } = await context.supabase.rpc("create_campaign", {
        p_brand_id: brand?.id ?? null,
        p_budget: row.budget,
        p_campaign_type: row.campaign_type,
        p_company_id: company.id,
        p_currency: row.currency,
        p_end_date: row.end_date,
        p_name: row.name,
        p_organization_id: context.organizationId,
        p_owner_user_id: row.owner_user_id,
        p_platform_ids: platformIds,
        p_start_date: row.start_date,
      });
      if (error) errors.push(`base de datos: ${error.code}`);
      else imported += 1;
    }
    results.push({
      errors,
      row: errors.length ? null : row,
      rowNumber: index + 2,
    });
  }

  return {
    imported,
    message: `Importación terminada: ${imported} de ${rows.length} campañas creadas.`,
    results,
    rows: [],
  };
}
