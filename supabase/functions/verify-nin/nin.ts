// Helpers for verify-nin, kept apart so they can be tested without starting the server.

export async function ninHmac(nin: string, key: string): Promise<string> {
  const enc = new TextEncoder();
  const k = await crypto.subtle.importKey("raw", enc.encode(key), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const sig = new Uint8Array(await crypto.subtle.sign("HMAC", k, enc.encode(nin)));
  return Array.from(sig, (b) => b.toString(16).padStart(2, "0")).join("");
}

export type NinRecord = { fullName: string | null; dateOfBirth: string | null; gender: "male" | "female" | null };

/** Reads Dojah's "entity" into the fields Joina compares. */
export function readDojahEntity(entity: Record<string, unknown> | null | undefined): NinRecord {
  const s = (v: unknown) => (typeof v === "string" ? v.trim() : "");
  const e = entity ?? {};
  const name = [s(e.first_name), s(e.middle_name), s(e.last_name)].filter((w) => w !== "").join(" ");
  const dob = s(e.date_of_birth);
  const g = s(e.gender).toLowerCase();
  return {
    fullName: name === "" ? null : name,
    dateOfBirth: /^\d{4}-\d{2}-\d{2}$/.test(dob) ? dob : null,
    gender: g === "male" || g === "m" ? "male" : g === "female" || g === "f" ? "female" : null,
  };
}
