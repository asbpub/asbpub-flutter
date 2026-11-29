import { routeSmsHook, SmsHookDO } from '../../asb-backend/src/sms-hook.js';

export { SmsHookDO };

const waitForAbort = (url, init) => new Promise((resolve, reject) => {
    const abort = () => {
        const error = new Error('aborted');
        error.name = 'AbortError';
        reject(error);
    };
    if (init.signal.aborted) abort();
    else init.signal.addEventListener('abort', abort);
});

// Staging-only switches. They are read here, never by the shared handler, so
// the production Worker cannot see them.
//   SMS_HOOK_FORCE_503=true  returns 503 before any reservation or send (test 11)
//   SMS_HOOK_FAKE_SMS=ok     simulates a successful send, spends no credit
//   SMS_HOOK_FAKE_SMS=fail   simulates a definite sms.ir rejection
//   SMS_HOOK_FAKE_SMS=slow   lets the real client time out without a network call
export default {
    async fetch(request, env) {
        const url = new URL(request.url);
        if (request.method === 'POST'
            && url.pathname === '/api/hooks/send-sms'
            && env.SMS_HOOK_FORCE_503 === 'true') {
            return new Response(null, { status: 503 });
        }

        const deps = {};
        if (env.SMS_HOOK_FAKE_SMS === 'ok') {
            deps.sendSms = async () => ({ kind: 'sent', httpStatus: 200 });
        } else if (env.SMS_HOOK_FAKE_SMS === 'fail') {
            deps.sendSms = async () => ({ kind: 'definite_failure', httpStatus: 400 });
        } else if (env.SMS_HOOK_FAKE_SMS === 'slow') {
            deps.fetchImpl = waitForAbort;
        }

        return routeSmsHook(request, env, deps);
    }
};
