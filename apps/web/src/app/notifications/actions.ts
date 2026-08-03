"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { z } from "zod";

import { requireCampaignContext } from "@/modules/campaigns/service";

const notificationSchema = z.string().uuid();

export async function markNotificationRead(formData: FormData) {
  const id = notificationSchema.safeParse(formData.get("notificationId"));
  if (!id.success) redirect("/notifications?error=invalid_input");

  const { supabase } = await requireCampaignContext();
  const { error } = await supabase.rpc("mark_notification_read", {
    p_notification_id: id.data,
  });
  if (error) redirect("/notifications?error=operation_failed");

  revalidatePath("/notifications");
}
