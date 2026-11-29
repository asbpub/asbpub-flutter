import { routeSmsHook, SmsHookDO } from '../asb-backend/src/sms-hook.js';

export { SmsHookDO };

// The only two routes this Worker answers. Anything else is the same silent
// 404, so probing the host cannot tell a mounted path from an unmounted one.
const ALLOWED = [
    ['POST', '/api/hooks/send-sms'],
    ['GET', '/api/hooks/send-sms/stats']
];

const notFound = () => new Response(null, { status: 404 });

export default {
    async fetch(request, env) {
        // Dormant until the flag is exactly the string "true". Any other value,
        // including "TRUE", "true " and an unset secret, answers 404 before the
        // router is even consulted.
        if (env.SMS_HOOK_ENABLED !== 'true') return notFound();

        const path = new URL(request.url).pathname;
        if (!ALLOWED.some(([method, route]) => method === request.method && route === path)) {
            return notFound();
        }

        // No third argument: the shared handler runs with its real store and
        // its real sms.ir client. The staging switches are read in
        // tools/sms-hook-staging/index.mjs and cannot be reached from here.
        return routeSmsHook(request, env);
    }
};
