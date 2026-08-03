"use server";

import { redirect } from "next/navigation";

import {
  archiveInputSchema,
  brandInputSchema,
  catalogIdSchema,
  companyInputSchema,
  platformInputSchema,
} from "@/modules/catalog/contracts";
import { requireCatalogContext } from "@/modules/catalog/service";

async function requireManager() {
  const context = await requireCatalogContext();

  if (!context.canManage) {
    redirect("/catalog/companies?error=forbidden");
  }

  if (context.aal !== "aal2") {
    redirect("/mfa?next=/catalog/companies");
  }

  return context;
}

function catalogErrorCode(code: string | undefined) {
  return code === "23505" ? "duplicate" : "operation_failed";
}

export async function createCompany(formData: FormData) {
  const parsed = companyInputSchema.safeParse({
    logoUrl: formData.get("logoUrl"),
    name: formData.get("name"),
  });

  if (!parsed.success) redirect("/catalog/companies?error=invalid_input");

  const context = await requireManager();
  const { data, error } = await context.supabase.rpc("create_company", {
    p_logo_url: parsed.data.logoUrl,
    p_name: parsed.data.name,
    p_organization_id: context.organizationId,
  });

  if (error || !data) {
    redirect(`/catalog/companies?error=${catalogErrorCode(error?.code)}`);
  }

  redirect(`/catalog/companies/${data}?created=1`);
}

export async function updateCompany(formData: FormData) {
  const id = catalogIdSchema.safeParse(formData.get("id"));
  const parsed = companyInputSchema.safeParse({
    logoUrl: formData.get("logoUrl"),
    name: formData.get("name"),
  });

  if (!id.success || !parsed.success) {
    redirect("/catalog/companies?error=invalid_input");
  }

  const { supabase } = await requireManager();
  const { error } = await supabase.rpc("update_company", {
    p_company_id: id.data,
    p_logo_url: parsed.data.logoUrl,
    p_name: parsed.data.name,
  });

  if (error) {
    redirect(
      `/catalog/companies/${id.data}?error=${catalogErrorCode(error.code)}`,
    );
  }

  redirect(`/catalog/companies/${id.data}?updated=1`);
}

export async function setCompanyStatus(formData: FormData) {
  const parsed = archiveInputSchema.safeParse({
    archived: formData.get("archived"),
    id: formData.get("id"),
  });

  if (!parsed.success) redirect("/catalog/companies?error=invalid_input");

  const { supabase } = await requireManager();
  const { error } = await supabase.rpc("set_company_archived", {
    p_archived: parsed.data.archived,
    p_company_id: parsed.data.id,
  });

  if (error) {
    redirect(
      `/catalog/companies/${parsed.data.id}?error=${catalogErrorCode(error.code)}`,
    );
  }

  redirect(`/catalog/companies/${parsed.data.id}?updated=1`);
}

export async function createBrand(formData: FormData) {
  const parsed = brandInputSchema.safeParse({
    companyId: formData.get("companyId"),
    logoUrl: formData.get("logoUrl"),
    name: formData.get("name"),
  });

  if (!parsed.success) redirect("/catalog/companies?error=invalid_input");

  const { supabase } = await requireManager();
  const { error } = await supabase.rpc("create_brand", {
    p_company_id: parsed.data.companyId,
    p_logo_url: parsed.data.logoUrl,
    p_name: parsed.data.name,
  });

  if (error) {
    redirect(
      `/catalog/companies/${parsed.data.companyId}?error=${catalogErrorCode(error.code)}`,
    );
  }

  redirect(`/catalog/companies/${parsed.data.companyId}?updated=1`);
}

export async function updateBrand(formData: FormData) {
  const id = catalogIdSchema.safeParse(formData.get("id"));
  const companyId = catalogIdSchema.safeParse(formData.get("companyId"));
  const parsed = companyInputSchema.safeParse({
    logoUrl: formData.get("logoUrl"),
    name: formData.get("name"),
  });

  if (!id.success || !companyId.success || !parsed.success) {
    redirect("/catalog/companies?error=invalid_input");
  }

  const { supabase } = await requireManager();
  const { error } = await supabase.rpc("update_brand", {
    p_brand_id: id.data,
    p_logo_url: parsed.data.logoUrl,
    p_name: parsed.data.name,
  });

  if (error) {
    redirect(
      `/catalog/companies/${companyId.data}?error=${catalogErrorCode(error.code)}`,
    );
  }

  redirect(`/catalog/companies/${companyId.data}?updated=1`);
}

export async function setBrandStatus(formData: FormData) {
  const companyId = catalogIdSchema.safeParse(formData.get("companyId"));
  const parsed = archiveInputSchema.safeParse({
    archived: formData.get("archived"),
    id: formData.get("id"),
  });

  if (!companyId.success || !parsed.success) {
    redirect("/catalog/companies?error=invalid_input");
  }

  const { supabase } = await requireManager();
  const { error } = await supabase.rpc("set_brand_archived", {
    p_archived: parsed.data.archived,
    p_brand_id: parsed.data.id,
  });

  if (error) {
    redirect(
      `/catalog/companies/${companyId.data}?error=${catalogErrorCode(error.code)}`,
    );
  }

  redirect(`/catalog/companies/${companyId.data}?updated=1`);
}

export async function createPlatform(formData: FormData) {
  const parsed = platformInputSchema.safeParse({
    code: formData.get("code"),
    name: formData.get("name"),
  });

  if (!parsed.success) redirect("/catalog/platforms?error=invalid_input");

  const context = await requireManager();
  const { error } = await context.supabase.rpc("create_platform", {
    p_code: parsed.data.code,
    p_name: parsed.data.name,
    p_organization_id: context.organizationId,
  });

  if (error) {
    redirect(`/catalog/platforms?error=${catalogErrorCode(error.code)}`);
  }

  redirect("/catalog/platforms?updated=1");
}

export async function updatePlatform(formData: FormData) {
  const id = catalogIdSchema.safeParse(formData.get("id"));
  const parsed = platformInputSchema.safeParse({
    code: formData.get("code"),
    name: formData.get("name"),
  });

  if (!id.success || !parsed.success) {
    redirect("/catalog/platforms?error=invalid_input");
  }

  const { supabase } = await requireManager();
  const { error } = await supabase.rpc("update_platform", {
    p_code: parsed.data.code,
    p_name: parsed.data.name,
    p_platform_id: id.data,
  });

  if (error) {
    redirect(`/catalog/platforms?error=${catalogErrorCode(error.code)}`);
  }

  redirect("/catalog/platforms?updated=1");
}

export async function setPlatformStatus(formData: FormData) {
  const parsed = archiveInputSchema.safeParse({
    archived: formData.get("archived"),
    id: formData.get("id"),
  });

  if (!parsed.success) redirect("/catalog/platforms?error=invalid_input");

  const { supabase } = await requireManager();
  const { error } = await supabase.rpc("set_platform_archived", {
    p_archived: parsed.data.archived,
    p_platform_id: parsed.data.id,
  });

  if (error) {
    redirect(`/catalog/platforms?error=${catalogErrorCode(error.code)}`);
  }

  redirect("/catalog/platforms?updated=1");
}
