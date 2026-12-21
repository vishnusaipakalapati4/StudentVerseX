import { createClient } from '@supabase/supabase-js';
import { getEnv } from '../config/env.js';

export function decodeVerifiedJwtClaims(token) {
  try {
    const payload = token?.split('.')?.[1];
    if (!payload) return null;
    const normalized = payload.replace(/-/g, '+').replace(/_/g, '/');
    const padded = normalized.padEnd(Math.ceil(normalized.length / 4) * 4, '=');
    return JSON.parse(Buffer.from(padded, 'base64').toString('utf8'));
  } catch {
    return null;
  }
}

export function hasEmailOtpProof(claims) {
  const authenticationMethods = Array.isArray(claims?.amr) ? claims.amr : [];
  return authenticationMethods.some((entry) =>
    typeof entry === 'string'
      ? entry === 'otp'
      : entry?.method === 'otp'
  );
}

/**
 * Verifies the caller's Supabase JWT using Supabase Auth.
 * Rejects unauthenticated requests before hitting server-side AI APIs.
 */
export async function requireAuth(req, res, next) {
  try {
    const authHeader = req.headers.authorization || '';
    const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';

    if (!token) {
      return res.status(401).json({
        error: 'Authentication required. Please sign in to use the AI Study Assistant.',
        code: 'UNAUTHORIZED',
      });
    }

    const { supabaseUrl, supabaseAnonKey } = getEnv();
    if (!supabaseUrl || !supabaseAnonKey) {
      return res.status(503).json({
        error: 'Server Supabase configuration is missing. Set SUPABASE_URL and SUPABASE_ANON_KEY in server/.env.',
        code: 'SUPABASE_NOT_CONFIGURED',
      });
    }

    const supabase = createClient(supabaseUrl, supabaseAnonKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const { data, error } = await supabase.auth.getUser(token);
    if (error || !data?.user) {
      return res.status(401).json({
        error: 'Invalid or expired session token. Please sign in again.',
        code: 'INVALID_TOKEN',
      });
    }

    const claims = decodeVerifiedJwtClaims(token);
    if (!hasEmailOtpProof(claims)) {
      return res.status(403).json({
        error: 'Email verification is required before using protected APIs.',
        code: 'EMAIL_VERIFICATION_REQUIRED',
      });
    }

    req.user = data.user;
    req.accessToken = token;
    return next();
  } catch (err) {
    return res.status(500).json({
      error: 'Authentication verification failed.',
      code: 'AUTH_ERROR',
      details: err.message,
    });
  }
}
