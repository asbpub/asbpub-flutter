// SMS hook core. No Cloudflare-only imports: unit tests load this file directly.
// The Durable Object wrapper in sms-hook.js is the only part that needs the
// Workers runtime.

export const HOOK_PATH = '/api/hooks/send-sms';
export const STATS_PATH = '/api/hooks/send-sms/stats';
export const STATS_HEADER = 'x-asb-sms-stats-secret';

export const DEFAULT_CAPS = Object.freeze({
    phoneMinute: 1,
    phoneHour: 3,
    phoneDay: 5,
    totalHour: 10,
    totalDay: 30
});

const CAP_ENV = Object.freeze({
    phoneMinute: 'SMS_CAP_PHONE_MINUTE',
    phoneHour: 'SMS_CAP_PHONE_HOUR',
    phoneDay: 'SMS_CAP_PHONE_DAY',
    totalHour: 'SMS_CAP_TOTAL_HOUR',
    totalDay: 'SMS_CAP_TOTAL_DAY'
});

const MINUTE = 60_000;
const HOUR = 3_600_000;
const DAY = 86_400_000;
const MAX_SIGNATURE_AGE_SECONDS = 300;
const SPENT_PREFIX = 'spent:';
const BLOCKED_PREFIX = 'blocked:';
const ID_PREFIX = 'id:';
const SMS_IR_URL = 'https://api.sms.ir/v1/send/verify';
const STATS_REASONS = ['cap_phone', 'cap_total', 'unsupported_number', 'sms_ir_failure'];

const textEncoder = new TextEncoder();

const bytesToHex = (bytes) => Array.from(bytes, (byte) => byte.toString(16).padStart(2, '0')).join('');

const base64ToBytes = (value) => {
    try {
        const binary = atob(value);
        const bytes = new Uint8Array(binary.length);
        for (let index = 0; index < binary.length; index += 1) {
            bytes[index] = binary.charCodeAt(index);
        }
        return bytes;
    } catch {
        return null;
    }
};

const timingSafeEqualBytes = (left, right) => {
    let difference = left.length ^ right.length;
    const length = Math.max(left.length, right.length);
    for (let index = 0; index < length; index += 1) {
        difference |= (left[index] || 0) ^ (right[index] || 0);
    }
    return difference === 0;
};

export const timingSafeEqualString = (left, right) => timingSafeEqualBytes(
    textEncoder.encode(String(left ?? '')),
    textEncoder.encode(String(right ?? ''))
);

const parseStandardWebhookSecret = (secret) => {
    let value = String(secret ?? '');
    if (value.startsWith('v1,')) value = value.slice(3);
    if (!value.startsWith('whsec_')) return null;
    return base64ToBytes(value.slice('whsec_'.length));
};

const isPositiveInteger = (value) => {
    if (typeof value === 'number') return Number.isSafeInteger(value) && value > 0;
    const text = String(value ?? '').trim();
    return /^[1-9]\d*$/.test(text) && Number.isSafeInteger(Number(text));
};

export const readCaps = (env = {}) => {
    const caps = { ...DEFAULT_CAPS };
    for (const [key, name] of Object.entries(CAP_ENV)) {
        const raw = env[name];
        if (raw === undefined || raw === null) continue;
        const text = String(raw).trim();
        if (!/^[1-9]\d*$/.test(text)) continue;
        const value = Number(text);
        if (!Number.isSafeInteger(value)) continue;
        caps[key] = value;
    }
    return caps;
};

const DEFAULT_TEMPLATE_PARAM = 'CODE';

export const readTemplateParam = (env = {}) => {
    const raw = env.SMS_IR_TEMPLATE_PARAM;
    if (raw === undefined || raw === null) return DEFAULT_TEMPLATE_PARAM;
    const text = String(raw).trim();
    return /^[A-Za-z0-9_]{1,64}$/.test(text) ? text : DEFAULT_TEMPLATE_PARAM;
};

export const normalizeIranPhone = (value) => {
    const match = /^(?:\+98|98)(9\d{9})$/.exec(String(value ?? ''));
    if (!match) return null;
    return { e164: `+98${match[1]}`, mobile: match[1] };
};

/* The hook's user object carries the current number in phone and, during a
   phone change, the pending number in new_phone. An email account adding a
   phone has only the latter. Two different numbers are ambiguous, so they are
   refused rather than guessed. */
const resolveSmsTarget = (user) => {
    const currentRaw = typeof user?.phone === 'string' ? user.phone.trim() : '';
    const nextRaw = typeof user?.new_phone === 'string' ? user.new_phone.trim() : '';
    if (currentRaw && nextRaw) {
        const current = normalizeIranPhone(currentRaw);
        const next = normalizeIranPhone(nextRaw);
        return current && next && current.e164 === next.e164 ? current : null;
    }
    if (nextRaw) return normalizeIranPhone(nextRaw);
    if (currentRaw) return normalizeIranPhone(currentRaw);
    return null;
};

export const hashPhone = async (e164, secret) => {
    const key = await crypto.subtle.importKey(
        'raw',
        textEncoder.encode(String(secret)),
        { name: 'HMAC', hash: 'SHA-256' },
        false,
        ['sign']
    );
    const signature = await crypto.subtle.sign('HMAC', key, textEncoder.encode(String(e164)));
    return bytesToHex(new Uint8Array(signature));
};

export const verifyStandardWebhook = async ({
    headers,
    rawBody,
    secret,
    nowMs = Date.now()
}) => {
    const id = headers?.get?.('webhook-id') || '';
    const timestamp = headers?.get?.('webhook-timestamp') || '';
    const signature = headers?.get?.('webhook-signature') || '';
    if (!id || !timestamp || !signature) return false;
    if (!/^\d+$/.test(timestamp)) return false;

    const timestampSeconds = Number(timestamp);
    if (!Number.isSafeInteger(timestampSeconds)) return false;
    const nowSeconds = Math.floor(nowMs / 1000);
    if (Math.abs(nowSeconds - timestampSeconds) > MAX_SIGNATURE_AGE_SECONDS) return false;

    const keyBytes = parseStandardWebhookSecret(secret);
    if (!keyBytes) return false;

    const key = await crypto.subtle.importKey(
        'raw',
        keyBytes,
        { name: 'HMAC', hash: 'SHA-256' },
        false,
        ['sign']
    );
    const mac = await crypto.subtle.sign(
        'HMAC',
        key,
        textEncoder.encode(`${id}.${timestamp}.${String(rawBody ?? '')}`)
    );
    const expected = new Uint8Array(mac);

    for (const entry of signature.split(/\s+/)) {
        const comma = entry.indexOf(',');
        if (comma < 0 || entry.slice(0, comma) !== 'v1') continue;
        const provided = base64ToBytes(entry.slice(comma + 1));
        if (provided && timingSafeEqualBytes(expected, provided)) return true;
    }
    return false;
};

const emptyStatsBucket = () => ({
    sent: 0,
    blocked_total: 0,
    blocked_by_reason: {
        cap_phone: 0,
        cap_total: 0,
        unsupported_number: 0,
        sms_ir_failure: 0
    }
});

const countWithin = (events, nowMs, windowMs) => events.filter(
    (event) => nowMs - event.ts < windowMs
).length;

const hourBucketOf = (nowMs) => Math.floor(nowMs / HOUR);

// Storage layout:
//   spent:<padded ts>:<webhook-id> -> event   bounded by the total daily cap
//   id:<webhook-id> -> spent key              only for spent rows
//   blocked:<hour bucket>:<reason> -> count    at most 24 buckets x 4 reasons
//
// A blocked request writes no row and no id index. A refund deletes its spent
// row and id index, then bumps the sms_ir_failure bucket.
export class SmsHookStore {
    constructor(storage) {
        this.storage = storage;
        this.queue = Promise.resolve();
    }

    _exclusive(task) {
        const run = this.queue.then(task, task);
        this.queue = run.then(() => undefined, () => undefined);
        return run;
    }

    async _listSpent() {
        const entries = await this.storage.list({ prefix: SPENT_PREFIX });
        return Array.from(entries.entries(), ([key, event]) => ({ key, ...event }));
    }

    _spentKey(event) {
        return `${SPENT_PREFIX}${String(event.ts).padStart(16, '0')}:${event.webhookId}`;
    }

    async _writeSpent(event) {
        const key = this._spentKey(event);
        await this.storage.put(key, event);
        await this.storage.put(`${ID_PREFIX}${event.webhookId}`, key);
        return key;
    }

    async _bumpBlocked(nowMs, reason) {
        if (!STATS_REASONS.includes(reason)) return;
        const key = `${BLOCKED_PREFIX}${hourBucketOf(nowMs)}:${reason}`;
        const current = Number(await this.storage.get(key));
        await this.storage.put(key, (Number.isFinite(current) ? current : 0) + 1);
    }

    async _prune(nowMs) {
        const spent = await this._listSpent();
        for (const event of spent) {
            if (nowMs - event.ts < DAY) continue;
            await this.storage.delete(event.key);
            const indexKey = `${ID_PREFIX}${event.webhookId}`;
            const indexed = await this.storage.get(indexKey);
            if (indexed === event.key) await this.storage.delete(indexKey);
        }

        const cutoffBucket = hourBucketOf(nowMs - DAY);
        const buckets = await this.storage.list({ prefix: BLOCKED_PREFIX });
        for (const key of buckets.keys()) {
            const bucket = Number(key.split(':')[1]);
            if (!Number.isSafeInteger(bucket)) continue;
            if (bucket <= cutoffBucket) await this.storage.delete(key);
        }
    }

    reserve({ webhookId, phoneHash, caps, nowMs }) {
        return this._exclusive(async () => {
            await this._prune(nowMs);

            // Only spent rows have an id index. A stale index after a partial
            // refund is dropped so this request is evaluated normally.
            const indexKey = `${ID_PREFIX}${webhookId}`;
            const existingKey = await this.storage.get(indexKey);
            if (existingKey) {
                const existingEvent = await this.storage.get(existingKey);
                if (existingEvent) return { ok: false, duplicate: true };
                await this.storage.delete(indexKey);
            }

            const spent = (await this._listSpent()).filter((event) => event.spent);
            const phoneEvents = spent.filter((event) => event.phoneHash === phoneHash);

            let reason = null;
            if (countWithin(phoneEvents, nowMs, MINUTE) >= caps.phoneMinute) reason = 'cap_phone';
            else if (countWithin(phoneEvents, nowMs, HOUR) >= caps.phoneHour) reason = 'cap_phone';
            else if (countWithin(phoneEvents, nowMs, DAY) >= caps.phoneDay) reason = 'cap_phone';
            else if (countWithin(spent, nowMs, HOUR) >= caps.totalHour) reason = 'cap_total';
            else if (countWithin(spent, nowMs, DAY) >= caps.totalDay) reason = 'cap_total';

            if (reason) {
                // Blocked ids are deliberately not remembered. A replay is
                // evaluated again and must never be answered 200 without a
                // send; the five-minute timestamp window is the replay limit.
                await this._bumpBlocked(nowMs, reason);
                return { ok: false, reason };
            }

            await this._writeSpent({
                webhookId,
                ts: nowMs,
                phoneHash,
                outcome: 'reserved',
                reason: null,
                spent: true
            });
            return { ok: true };
        });
    }

    recordBlocked({ reason, nowMs }) {
        return this._exclusive(async () => {
            await this._prune(nowMs);
            // No row and no id index: a replay of a blocked request is
            // evaluated again, never answered 200 without a send. The
            // five-minute timestamp window remains the replay limit.
            await this._bumpBlocked(nowMs, reason);
            return { ok: true };
        });
    }

    markOutcome({ webhookId, outcome, reason = null, nowMs = Date.now() }) {
        return this._exclusive(async () => {
            const indexKey = `${ID_PREFIX}${webhookId}`;
            const key = await this.storage.get(indexKey);
            if (!key) return false;

            const event = await this.storage.get(key);
            if (!event) {
                await this.storage.delete(indexKey);
                return false;
            }

            if (outcome === 'blocked') {
                // A definite sms.ir failure frees the slot: delete the row and
                // its index, then record the reason in its hourly bucket.
                await this._bumpBlocked(nowMs, reason);
                await this.storage.delete(key);
                await this.storage.delete(indexKey);
                return true;
            }

            event.outcome = outcome;
            event.reason = reason;
            event.spent = true;
            await this.storage.put(key, event);
            return true;
        });
    }

    async stats(nowMs) {
        const result = {
            last_hour: emptyStatsBucket(),
            last_24h: emptyStatsBucket()
        };

        const spent = await this._listSpent();
        for (const event of spent) {
            if (event.outcome !== 'sent' && event.outcome !== 'ambiguous') continue;
            const age = nowMs - event.ts;
            if (age < 0) continue;
            if (age < HOUR) result.last_hour.sent += 1;
            if (age < DAY) result.last_24h.sent += 1;
        }

        // Blocked counts come from hourly buckets, so these two windows are
        // hour-aligned; sent counts from spent rows are exact.
        const cutoffHour = hourBucketOf(nowMs - HOUR);
        const cutoffDay = hourBucketOf(nowMs - DAY);
        const buckets = await this.storage.list({ prefix: BLOCKED_PREFIX });
        for (const [key, rawCount] of buckets.entries()) {
            const parts = key.split(':');
            if (parts.length < 3) continue;
            const bucket = Number(parts[1]);
            const reason = parts[2];
            if (!Number.isSafeInteger(bucket) || !STATS_REASONS.includes(reason)) continue;
            if (bucket * HOUR > nowMs) continue;
            const count = Number(rawCount);
            if (!Number.isFinite(count) || count <= 0) continue;

            for (const [name, cutoff] of [['last_hour', cutoffHour], ['last_24h', cutoffDay]]) {
                if (bucket <= cutoff) continue;
                result[name].blocked_total += count;
                result[name].blocked_by_reason[reason] += count;
            }
        }

        return result;
    }
}

export const sendSmsIr = async ({
    apiKey,
    templateId,
    mobile,
    otp,
    fetchImpl = fetch,
    timeoutMs = 4000,
    templateParam = 'CODE'
}) => {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), Number(timeoutMs) || 4000);

    try {
        const response = await fetchImpl(SMS_IR_URL, {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json',
                Accept: 'application/json',
                'x-api-key': apiKey
            },
            body: JSON.stringify({
                mobile,
                templateId,
                parameters: [{ name: templateParam, value: otp }]
            }),
            signal: controller.signal
        });

        if (response.status >= 200 && response.status < 300) {
            let data;
            try {
                data = await response.json();
            } catch {
                return { kind: 'ambiguous', httpStatus: response.status };
            }
            if (!data || typeof data !== 'object' || typeof data.status !== 'number') {
                return { kind: 'ambiguous', httpStatus: response.status };
            }
            return data.status === 1
                ? { kind: 'sent', httpStatus: response.status }
                : { kind: 'definite_failure', httpStatus: response.status };
        }

        if (response.status >= 400 && response.status < 500) {
            return { kind: 'definite_failure', httpStatus: response.status };
        }
        return { kind: 'ambiguous', httpStatus: response.status };
    } catch (error) {
        return {
            kind: 'ambiguous',
            timedOut: Boolean(error && error.name === 'AbortError')
        };
    } finally {
        clearTimeout(timer);
    }
};

const defaultLog = (entry) => {
    console.log(JSON.stringify({ event: 'sms_hook', ...entry }));
};

const json = (payload, status = 200) => new Response(JSON.stringify(payload), {
    status,
    headers: {
        'Content-Type': 'application/json; charset=utf-8',
        'Cache-Control': 'no-store'
    }
});

const notFound = () => new Response(null, { status: 404 });

// Supabase Auth rejects a bodiless 200 from this hook with
// hook_payload_invalid_content_type. The SMS has already been sent by then, so
// an empty response would turn a delivery into a client-facing error.
const emptyOk = () => json({});

const jsonError = (status, message) => json({
    error: {
        http_code: status,
        message
    }
}, status);

export const durableObjectStore = (env) => {
    const id = env.SMS_HOOK_DO.idFromName('sms-hook');
    const stub = env.SMS_HOOK_DO.get(id);
    const call = async (path, body) => {
        const response = await stub.fetch(`https://sms-hook-do${path}`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify(body)
        });
        if (!response.ok) throw new Error(`sms hook DO ${path} failed with ${response.status}`);
        return response.json();
    };

    return {
        reserve: (body) => call('/reserve', body),
        recordBlocked: (body) => call('/record-blocked', body),
        markOutcome: (body) => call('/mark-outcome', body),
        stats: (nowMs) => call('/stats', { nowMs })
    };
};

const isHookConfigured = (env) => (
    String(env.SMS_HOOK_ENABLED ?? '') === 'true'
    && Boolean(env.SMS_HOOK_SECRET)
    && Boolean(env.SMS_IR_API_KEY)
    && Boolean(env.SMS_PHONE_HASH_SECRET)
    && isPositiveInteger(env.SMS_IR_TEMPLATE_ID)
    && Boolean(env.SMS_HOOK_DO)
);

const isStatsConfigured = (env) => (
    String(env.SMS_HOOK_ENABLED ?? '') === 'true'
    && Boolean(env.SMS_HOOK_STATS_SECRET)
    && Boolean(env.SMS_HOOK_DO)
);

export const handleSendSms = async (request, env, deps = {}) => {
    if (!isHookConfigured(env)) return notFound();

    const now = deps.now || (() => Date.now());
    const log = deps.log || defaultLog;
    const nowMs = now();
    const rawBody = await request.text();
    const webhookId = request.headers.get('webhook-id') || '';

    const valid = await verifyStandardWebhook({
        headers: request.headers,
        rawBody,
        secret: env.SMS_HOOK_SECRET,
        nowMs
    });
    if (!valid || !webhookId) return jsonError(401, 'unauthorized');

    let payload;
    try {
        payload = JSON.parse(rawBody);
    } catch {
        return jsonError(400, 'invalid_request');
    }

    const otp = payload?.sms?.otp;
    if (typeof otp !== 'string' || otp.length === 0) {
        return jsonError(400, 'invalid_request');
    }

    const phone = resolveSmsTarget(payload?.user);
    const store = deps.store || durableObjectStore(env);

    if (!phone) {
        try {
            await store.recordBlocked({ webhookId, reason: 'unsupported_number', nowMs });
        } catch {
            // The refusal still stands; stats must never turn a 400 into a send.
        }
        log({ webhook_id: webhookId, outcome: 'blocked', reason: 'unsupported_number' });
        return jsonError(400, 'phone_not_supported');
    }

    const phoneHash = await hashPhone(phone.e164, env.SMS_PHONE_HASH_SECRET);
    const caps = readCaps(env);

    let reservation;
    try {
        reservation = await store.reserve({ webhookId, phoneHash, caps, nowMs });
    } catch {
        return jsonError(500, 'internal_error');
    }

    if (reservation.duplicate) return emptyOk();
    if (!reservation.ok) {
        log({ webhook_id: webhookId, outcome: 'blocked', reason: reservation.reason });
        return jsonError(400, reservation.reason);
    }

    let result;
    try {
        result = await (deps.sendSms || sendSmsIr)({
            apiKey: env.SMS_IR_API_KEY,
            templateId: Number(env.SMS_IR_TEMPLATE_ID),
            mobile: phone.mobile,
            otp,
            templateParam: readTemplateParam(env),
            fetchImpl: deps.fetchImpl || fetch,
            timeoutMs: deps.timeoutMs ?? 4000
        });
    } catch {
        result = { kind: 'ambiguous' };
    }

    if (result.kind === 'definite_failure') {
        try {
            await store.markOutcome({
                webhookId,
                outcome: 'blocked',
                reason: 'sms_ir_failure',
                nowMs
            });
        } catch {
            // The slot may stay spent, but returning 400 is still correct: the
            // message was definitely not sent.
        }
        log({
            webhook_id: webhookId,
            outcome: 'blocked',
            reason: 'sms_ir_failure',
            sms_ir_status: result.httpStatus ?? null
        });
        return jsonError(400, 'sms_ir_failure');
    }

    const outcome = result.kind === 'sent' ? 'sent' : 'ambiguous';
    try {
        await store.markOutcome({ webhookId, outcome, nowMs });
    } catch {
        // The SMS has already left; a 500 here could invite a retry and a
        // second SMS. The reservation already keeps the slot spent.
    }
    log({
        webhook_id: webhookId,
        outcome,
        sms_ir_status: result.httpStatus ?? null
    });
    return emptyOk();
};

export const handleSmsStats = async (request, env, deps = {}) => {
    if (request.method !== 'GET' || !isStatsConfigured(env)) return notFound();

    const provided = request.headers.get(STATS_HEADER);
    if (!provided || !timingSafeEqualString(provided, env.SMS_HOOK_STATS_SECRET)) {
        return notFound();
    }

    const now = deps.now || (() => Date.now());
    const store = deps.store || durableObjectStore(env);
    const stats = await store.stats(now());
    return json(stats);
};

export const routeSmsHook = async (request, env, deps = {}) => {
    const url = new URL(request.url);

    if (url.pathname === HOOK_PATH) {
        if (request.method !== 'POST') return notFound();
        return handleSendSms(request, env, deps);
    }

    if (url.pathname === STATS_PATH) {
        if (request.method !== 'GET') return notFound();
        return handleSmsStats(request, env, deps);
    }

    return notFound();
};
