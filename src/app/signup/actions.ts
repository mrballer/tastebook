"use server";

import { createClient } from "@/lib/supabase/server";
import { generateSlug } from "@/lib/slug";

export async function signup(formData: FormData) {
  const supabase = await createClient();

  const displayName = formData.get("displayName") as string;
  const slug = generateSlug(formData.get("slug") as string);

  if (!slug) {
    return { error: "Bitte einen gültigen Slug eingeben." };
  }

  // Nur ein Hinweis, kein Abbruch: die Vergabe ist prinzipiell TOCTOU, und der
  // Trigger handle_new_user() loest eine Kollision selbst auf (anna -> anna-2).
  // Ein harter Abbruch hier wuerde eine Registrierung verhindern, die
  // funktioniert haette. maybeSingle() statt single(), weil single() bei null
  // Treffern zusaetzlich einen PGRST116-Fehler erzeugt.
  const { data: existing } = await supabase
    .from("profiles")
    .select("id")
    .eq("slug", slug)
    .maybeSingle();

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

  return { success: true, slugTaken: Boolean(existing), requestedSlug: slug };
}
