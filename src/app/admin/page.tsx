import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { AdminUserList } from "@/components/admin-user-list";

export default async function AdminPage() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) redirect("/login");

  const { data: profile } = await supabase
    .from("profiles")
    .select("role")
    .eq("id", user.id)
    .single();

  if (profile?.role !== "admin") redirect("/dashboard");

  // E-Mail-Adressen sind seit Abschnitt 8 der Migration spaltenweise gesperrt;
  // select("*") auf profiles wuerde mit 42501 scheitern. Die RPC ist
  // security definer und prueft selbst per private.is_admin().
  //
  // Abweichend von den uebrigen Abfragen im Repo wird `error` hier geprueft:
  // ein Fehlschlag muss sichtbar werden, statt eine leere Nutzerliste
  // vorzutaeuschen.
  const { data: users, error } = await supabase.rpc("admin_list_profiles");

  if (error) {
    return (
      <div className="space-y-6">
        <h1 className="text-2xl font-bold">Admin Panel</h1>
        <p className="text-sm text-red-500">
          Die Nutzerliste konnte nicht geladen werden: {error.message}
        </p>
      </div>
    );
  }

  return (
    <div className="space-y-6">
      <h1 className="text-2xl font-bold">Admin Panel</h1>
      <AdminUserList users={users || []} />
    </div>
  );
}
