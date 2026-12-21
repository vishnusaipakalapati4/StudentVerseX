import test from 'node:test';
import assert from 'node:assert/strict';
import { createApp } from '../app.js';
import { decodeVerifiedJwtClaims, hasEmailOtpProof } from '../middleware/auth.js';

async function withServer(fn) {
  const app = createApp();
  const server = app.listen(0);
  const { port } = server.address();
  const baseUrl = `http://127.0.0.1:${port}`;
  try {
    await fn(baseUrl);
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
}

test('GET /api/health returns ok', async () => {
  await withServer(async (baseUrl) => {
    const res = await fetch(`${baseUrl}/api/health`);
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.equal(body.ok, true);
  });
});

test('GET /api/ai/status reports unconfigured when no API key is set', async () => {
  const prevGemini = process.env.GEMINI_API_KEY;
  const prevOpenAi = process.env.OPENAI_API_KEY;
  delete process.env.GEMINI_API_KEY;
  delete process.env.OPENAI_API_KEY;

  try {
    await withServer(async (baseUrl) => {
      const res = await fetch(`${baseUrl}/api/ai/status`);
      assert.equal(res.status, 200);
      const body = await res.json();
      assert.equal(body.configured, false);
      assert.equal(body.model, null);
    });
  } finally {
    if (prevGemini !== undefined) process.env.GEMINI_API_KEY = prevGemini;
    if (prevOpenAi !== undefined) process.env.OPENAI_API_KEY = prevOpenAi;
  }
});

test('POST /api/ai/chat rejects unauthenticated requests with 401', async () => {
  await withServer(async (baseUrl) => {
    const res = await fetch(`${baseUrl}/api/ai/chat`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ prompt: 'Explain binary trees' }),
    });
    assert.equal(res.status, 401);
    const body = await res.json();
    assert.equal(body.code, 'UNAUTHORIZED');
  });
});

test('Rejects disallowed CORS origins with 403 and unknown routes with 404', async () => {
  await withServer(async (baseUrl) => {
    const corsRes = await fetch(`${baseUrl}/api/health`, {
      headers: { Origin: 'https://untrusted-origin.example.com' },
    });
    assert.equal(corsRes.status, 403);
    const corsBody = await corsRes.json();
    assert.equal(corsBody.code, 'CORS_FORBIDDEN');

    const notFoundRes = await fetch(`${baseUrl}/api/does-not-exist`);
    assert.equal(notFoundRes.status, 404);
    const nfBody = await notFoundRes.json();
    assert.equal(nfBody.code, 'NOT_FOUND');
  });
});

test('Email OTP authentication proof rejects password-only sessions', () => {
  const encode = (value) =>
    Buffer.from(JSON.stringify(value))
      .toString('base64')
      .replace(/=/g, '')
      .replace(/\+/g, '-')
      .replace(/\//g, '_');

  const passwordToken = `header.${encode({ amr: [{ method: 'password', timestamp: 1 }] })}.signature`;
  const otpToken = `header.${encode({ amr: [{ method: 'otp', timestamp: 1 }] })}.signature`;

  assert.equal(hasEmailOtpProof(decodeVerifiedJwtClaims(passwordToken)), false);
  assert.equal(hasEmailOtpProof(decodeVerifiedJwtClaims(otpToken)), true);
});
