"use server";

import { redirect } from "next/navigation";

import {
  createCampaignSchema,
  metricInputSchema,
  transitionCampaignSchema,
  updateCampaignSchema,
} from "@/modules/campaigns/contracts";
import {
  campaignMutationError,
  requireCampaignContext,
} from "@/modules/campaigns/service";

export async function createCampaign(formData: FormData) {
  const parsed = createCampaignSchema.safeParse({
    brandId: formData.get("brandId"),
    budget: formData.get("budget"),
    campaignType: formData.get("campaignType"),
    companyId: formData.get("companyId"),
    currency: formData.get("currency"),
    endDate: formData.get("endDate"),
    name: formData.get("name"),
    ownerUserId: formData.get("ownerUserId"),
    platformIds: formData.getAll("platformIds"),
    startDate: formData.get("startDate"),
  });

  if (!parsed.success) redirect("/campaigns/new?error=invalid_input");

  const context = await requireCampaignContext();
  const { data, error } = await context.supabase.rpc("create_campaign", {
    p_brand_id: parsed.data.brandId,
    p_budget: parsed.data.budget,
    p_campaign_type: parsed.data.campaignType,
    p_company_id: parsed.data.companyId,
    p_currency: parsed.data.currency,
    p_end_date: parsed.data.endDate,
    p_name: parsed.data.name,
    p_organization_id: context.organizationId,
    p_owner_user_id: parsed.data.ownerUserId,
    p_platform_ids: parsed.data.platformIds,
    p_start_date: parsed.data.startDate,
  });

  if (error || !data) {
    redirect(`/campaigns/new?error=${campaignMutationError(error?.code)}`);
  }

  redirect(`/campaigns/${data}?created=1`);
}

export async function updateCampaign(formData: FormData) {
  const parsed = updateCampaignSchema.safeParse({
    brandId: formData.get("brandId"),
    budget: formData.get("budget"),
    campaignId: formData.get("campaignId"),
    campaignType: formData.get("campaignType"),
    currency: formData.get("currency"),
    endDate: formData.get("endDate"),
    expectedVersion: formData.get("expectedVersion"),
    name: formData.get("name"),
    ownerUserId: formData.get("ownerUserId"),
    platformIds: formData.getAll("platformIds"),
    startDate: formData.get("startDate"),
  });

  if (!parsed.success) redirect("/campaigns?error=invalid_input");

  const { supabase } = await requireCampaignContext();
  const { error } = await supabase.rpc("update_campaign", {
    p_budget: parsed.data.budget,
    p_campaign_id: parsed.data.campaignId,
    p_campaign_type: parsed.data.campaignType,
    p_currency: parsed.data.currency,
    p_end_date: parsed.data.endDate,
    p_expected_version: parsed.data.expectedVersion,
    p_name: parsed.data.name,
    p_owner_user_id: parsed.data.ownerUserId,
    p_platform_ids: parsed.data.platformIds,
    p_start_date: parsed.data.startDate,
  });

  if (error) {
    redirect(
      `/campaigns/${parsed.data.campaignId}?error=${campaignMutationError(error.code)}`,
    );
  }

  redirect(`/campaigns/${parsed.data.campaignId}?updated=1`);
}

export async function transitionCampaign(formData: FormData) {
  const parsed = transitionCampaignSchema.safeParse({
    campaignId: formData.get("campaignId"),
    expectedVersion: formData.get("expectedVersion"),
    reason: formData.get("reason"),
    target: formData.get("target"),
  });

  if (!parsed.success) redirect("/campaigns?error=invalid_input");

  const { supabase } = await requireCampaignContext();
  const { error } = await supabase.rpc("transition_campaign", {
    p_campaign_id: parsed.data.campaignId,
    p_expected_version: parsed.data.expectedVersion,
    p_reason: parsed.data.reason,
    p_target: parsed.data.target,
  });

  if (error) {
    redirect(
      `/campaigns/${parsed.data.campaignId}?error=${campaignMutationError(error.code)}`,
    );
  }

  redirect(`/campaigns/${parsed.data.campaignId}?updated=1`);
}

export async function reopenCampaign(formData: FormData) {
  const parsed = transitionCampaignSchema.omit({ target: true }).safeParse({
    campaignId: formData.get("campaignId"),
    expectedVersion: formData.get("expectedVersion"),
    reason: formData.get("reason"),
  });

  if (!parsed.success) redirect("/campaigns?error=invalid_input");

  const context = await requireCampaignContext();

  if (context.aal !== "aal2" || !context.canManage) {
    redirect(`/mfa?next=/campaigns/${parsed.data.campaignId}`);
  }

  const { error } = await context.supabase.rpc("reopen_campaign", {
    p_campaign_id: parsed.data.campaignId,
    p_expected_version: parsed.data.expectedVersion,
    p_reason: parsed.data.reason,
  });

  if (error) {
    redirect(
      `/campaigns/${parsed.data.campaignId}?error=${campaignMutationError(error.code)}`,
    );
  }

  redirect(`/campaigns/${parsed.data.campaignId}?updated=1`);
}

export async function recordMetric(formData: FormData) {
  const parsed = metricInputSchema.safeParse({
    acquisitions: formData.get("acquisitions"),
    asOfDate: formData.get("asOfDate"),
    campaignId: formData.get("campaignId"),
    clicks: formData.get("clicks"),
    conversions: formData.get("conversions"),
    impressions: formData.get("impressions"),
    leads: formData.get("leads"),
    periodEnd: formData.get("periodEnd"),
    periodStart: formData.get("periodStart"),
    platformId: formData.get("platformId"),
    revenue: formData.get("revenue"),
    source: formData.get("source"),
    spend: formData.get("spend"),
  });

  if (!parsed.success) redirect("/campaigns?error=invalid_input");

  const { supabase } = await requireCampaignContext();
  const { error } = await supabase.rpc("record_campaign_metric", {
    p_acquisitions: parsed.data.acquisitions,
    p_as_of_date: parsed.data.asOfDate,
    p_campaign_id: parsed.data.campaignId,
    p_clicks: parsed.data.clicks,
    p_conversions: parsed.data.conversions,
    p_impressions: parsed.data.impressions,
    p_leads: parsed.data.leads,
    p_period_end: parsed.data.periodEnd,
    p_period_start: parsed.data.periodStart,
    p_platform_id: parsed.data.platformId,
    p_revenue: parsed.data.revenue,
    p_source: parsed.data.source,
    p_spend: parsed.data.spend,
  });

  if (error) {
    redirect(
      `/campaigns/${parsed.data.campaignId}?error=${campaignMutationError(error.code)}`,
    );
  }

  redirect(`/campaigns/${parsed.data.campaignId}?metric=1`);
}
