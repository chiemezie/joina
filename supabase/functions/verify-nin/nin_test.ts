import { assertEquals, assertNotEquals } from "jsr:@std/assert@1";
import { ninHmac, readDojahEntity } from "./nin.ts";

Deno.test("reads Dojah's sample record", () => {
  // The example on Dojah's NIN lookup page.
  const r = readDojahEntity({ first_name: "John", last_name: "Musa", middle_name: "Doe", gender: "Male", date_of_birth: "1982-01-01" });
  assertEquals(r, { fullName: "John Doe Musa", dateOfBirth: "1982-01-01", gender: "male" });
});

Deno.test("missing or odd fields become null", () => {
  assertEquals(readDojahEntity(undefined), { fullName: null, dateOfBirth: null, gender: null });
  assertEquals(readDojahEntity({ gender: "F", date_of_birth: "01-01-1982" }).gender, "female");
  assertEquals(readDojahEntity({ date_of_birth: "01-01-1982" }).dateOfBirth, null);
});

Deno.test("the NIN hash is keyed and stable", async () => {
  const key = "k".repeat(32);
  const a = await ninHmac("70123456789", key);
  assertEquals(a, await ninHmac("70123456789", key));
  assertEquals(a.length, 64);
  assertNotEquals(a, await ninHmac("70123456789", "x".repeat(32)));
  assertNotEquals(a, await ninHmac("70123456780", key));
});
