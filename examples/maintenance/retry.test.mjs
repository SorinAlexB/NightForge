import { strict as assert } from "node:assert";
import test from "node:test";
import { limit } from "./retry.mjs";

test("zero disables retries", () => assert.equal(limit(0), 0));
test("missing limit uses default", () => assert.equal(limit(), 3));
