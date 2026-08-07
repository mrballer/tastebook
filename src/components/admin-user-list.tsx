"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import { Button } from "@/components/ui/button";
import { Badge } from "@/components/ui/badge";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import type { Database } from "@/types/database.types";
import { Check, X, Shield } from "lucide-react";

// Aus den generierten Typen abgeleitet statt handgepflegt: aendert sich der
// Spaltensatz von public.admin_list_profiles(), bricht es hier sofort.
type UserProfile =
  Database["public"]["Functions"]["admin_list_profiles"]["Returns"][number];

export function AdminUserList({ users }: { users: UserProfile[] }) {
  const router = useRouter();
  const supabase = createClient();

  async function approveUser(id: string) {
    await supabase
      .from("profiles")
      .update({ is_approved: true, role: "owner" })
      .eq("id", id);
    router.refresh();
  }

  async function toggleAdmin(id: string, currentRole: string) {
    const newRole = currentRole === "admin" ? "owner" : "admin";
    await supabase.from("profiles").update({ role: newRole }).eq("id", id);
    router.refresh();
  }

  const pending = users.filter((u) => !u.is_approved);
  const approved = users.filter((u) => u.is_approved);

  return (
    <div className="space-y-6">
      {pending.length > 0 && (
        <Card>
          <CardHeader>
            <CardTitle>Ausstehende Freigaben ({pending.length})</CardTitle>
          </CardHeader>
          <CardContent className="space-y-3">
            {pending.map((u) => (
              <div
                key={u.id}
                className="flex items-center justify-between rounded-lg border p-3"
              >
                <div>
                  <p className="font-medium">{u.display_name}</p>
                  <p className="text-sm text-muted-foreground">{u.email}</p>
                  <p className="text-xs text-muted-foreground">
                    Slug: {u.slug} | Registriert:{" "}
                    {new Date(u.created_at).toLocaleDateString("de-DE")}
                  </p>
                </div>
                <Button size="sm" onClick={() => approveUser(u.id)}>
                  <Check className="mr-1 h-4 w-4" />
                  Freigeben
                </Button>
              </div>
            ))}
          </CardContent>
        </Card>
      )}

      <Card>
        <CardHeader>
          <CardTitle>Alle User ({approved.length})</CardTitle>
        </CardHeader>
        <CardContent className="space-y-3">
          {approved.map((u) => (
            <div
              key={u.id}
              className="flex items-center justify-between rounded-lg border p-3"
            >
              <div className="flex items-center gap-3">
                <div>
                  <p className="font-medium">{u.display_name}</p>
                  <p className="text-sm text-muted-foreground">{u.email}</p>
                </div>
                <Badge variant={u.role === "admin" ? "default" : "secondary"}>
                  {u.role}
                </Badge>
              </div>
              <Button
                size="sm"
                variant="outline"
                onClick={() => toggleAdmin(u.id, u.role)}
              >
                <Shield className="mr-1 h-4 w-4" />
                {u.role === "admin" ? "Admin entfernen" : "Zum Admin"}
              </Button>
            </div>
          ))}
        </CardContent>
      </Card>
    </div>
  );
}
