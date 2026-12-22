import { PGlite } from "@electric-sql/pglite";
import { readFileSync, readdirSync } from "node:fs";
import { resolve } from "node:path";
import { afterAll, beforeAll, describe, expect, it } from "vitest";

// Real PostgreSQL in memory; never connects to Supabase or production.
let db: PGlite;
const dir = resolve(process.cwd(), "supabase/migrations");
const base = "202608270001_geobot_integration.sql";
const fix = "202612220001_rate_limit_allow_delete.sql";
const geobot =
  "select * from check_and_record_geobot_rate_limit('geobot','/api/internal/v1/links/{id}',$1,$2,5,5,5)";
const alcance =
  "select * from check_and_record_integration_rate_limit_v2('alcance_ia','/api/internal/v1/links/{id}',$1,$2,5,5,5)";

beforeAll(async () => {
  db = new PGlite();
  await db.exec(
    "create role anon; create role authenticated; create role service_role; create schema auth; create table auth.users(id uuid primary key);",
  );
  for (const file of readdirSync(dir)
    .filter((file) => file.endsWith(".sql") && file <= base)
    .sort()) {
    await db.exec(readFileSync(resolve(dir, file), "utf8"));
  }
}, 30000);
afterAll(async () => {
  await db?.close();
});

describe("rate limit accepts DELETE", () => {
  it("rejected DELETE before the fix, which made every deletion answer 503", async () => {
    await expect(db.query(geobot, ["DELETE", "delete_before_1"])).rejects.toThrow(
      /invalid rate limit configuration/,
    );
    await expect(db.query(alcance, ["DELETE", "delete_before_2"])).rejects.toThrow(
      /invalid rate limit configuration/,
    );
  });
  it("records DELETE for both integrations after the fix", async () => {
    await db.exec(readFileSync(resolve(dir, fix), "utf8"));
    for (const [sql, id] of [
      [geobot, "delete_after_1"],
      [alcance, "delete_after_2"],
    ]) {
      const row = (await db.query<{ allowed: boolean }>(sql, ["DELETE", id])).rows[0];
      expect(row.allowed).toBe(true);
    }
    const events = await db.query<{ method: string }>(
      "select method from integration_api_events where request_id in ('delete_after_1','delete_after_2')",
    );
    expect(events.rows).toEqual([{ method: "DELETE" }, { method: "DELETE" }]);
  });
  it("still rejects unknown methods and keeps execution restricted to service_role", async () => {
    await expect(db.query(geobot, ["PUT", "delete_after_3"])).rejects.toThrow(
      /invalid rate limit configuration/,
    );
    for (const fn of [
      "check_and_record_geobot_rate_limit(text,text,text,text,int,int,int)",
      "check_and_record_integration_rate_limit_v2(text,text,text,text,int,int,int)",
    ]) {
      const grants = await db.query<{ anon: boolean; service: boolean }>(
        "select has_function_privilege('anon',$1,'execute') as anon, has_function_privilege('service_role',$1,'execute') as service",
        [`public.${fn}`],
      );
      expect(grants.rows[0]).toEqual({ anon: false, service: true });
    }
  });
});
