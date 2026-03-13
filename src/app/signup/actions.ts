"use server";

import { createClient } from "@/lib/supabase/server";

export async function signup(formData: FormData) {
  const supabase = await createClient();

  const displayName = formData.get("displayName") as string;
  const slug = (formData.get("slug") as string)
    .toLowerCase()
    .replace(/[^a-z0-9\s-]/g, "")
    .replace(/\s+/g, "-")
    .replace(/-+/g, "-")
    .trim();

  if (!slug) {
    return { error: "Bitte einen gültigen Slug eingeben." };
  }

  // Check slug uniqueness
  const { data: existing } = await supabase
    .from("profiles")
    .select("id")
    .eq("slug", slug)
    .single();

  if (existing) {
    return { error: "Dieser Slug ist bereits vergeben." };
  }

  const { error } = await supabase.auth.signUp({
    email: formData.get("email") as string,
    password: formData.get("password") as string,
    options: {
      data: {
        display_name: displayName,
        slug,
      },
    },
  });

  if (error) {
    return { error: error.message };
  }

  return { success: true };
}
