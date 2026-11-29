import { DurableObject } from "cloudflare:workers";
import {
    handleSendSms,
    handleSmsStats,
    routeSmsHook,
    SmsHookStore
} from "./sms-hook-core.mjs";

export { handleSendSms, handleSmsStats, routeSmsHook };

// Production runs this hook as its own Worker, in asb-sms-hook/, with its own
// SMS_HOOK_DO binding and its own first migration tag (v1).
//
// Do not add this class to the "forms" Worker. A Durable Object class cannot be
// added to a deployed Worker without breaking that Worker's version rollback,
// and "forms" carries credentials the hook must never hold.
//
// tools/sms-hook-staging is a third, separate Worker with disposable counters.

export class SmsHookDO extends DurableObject {
    constructor(ctx, env) {
        super(ctx, env);
        this.ctx = ctx;
        this.store = new SmsHookStore(ctx.storage);
    }

    async fetch(request) {
        if (request.method !== 'POST') return new Response(null, { status: 404 });

        let body;
        try {
            body = await request.json();
        } catch {
            return new Response(null, { status: 400 });
        }

        const url = new URL(request.url);
        let result;
        if (url.pathname === '/reserve') result = await this.store.reserve(body);
        else if (url.pathname === '/record-blocked') result = await this.store.recordBlocked(body);
        else if (url.pathname === '/mark-outcome') result = await this.store.markOutcome(body);
        else if (url.pathname === '/stats') result = await this.store.stats(body.nowMs ?? Date.now());
        else return new Response(null, { status: 404 });

        return new Response(JSON.stringify(result), {
            status: 200,
            headers: { 'Content-Type': 'application/json; charset=utf-8' }
        });
    }
}
