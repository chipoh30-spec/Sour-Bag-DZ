const {
    authenticateAdmin,
    requireSameOrigin,
    sendJson
} = require('../../server/supabase-rest');

module.exports = async function handler(req, res) {
    if (req.method !== 'POST') {
        res.setHeader('Allow', 'POST');
        return sendJson(res, 405, { error: 'Method not allowed' });
    }
    if (!requireSameOrigin(req, res)) {
        return;
    }

    try {
        const admin = await authenticateAdmin(req);
        if (admin.error) {
            return sendJson(res, admin.status, { error: admin.error });
        }

        const token = process.env.TELEGRAM_BOT_TOKEN;
        const chatId = process.env.TELEGRAM_CHAT_ID;
        if (!token || !chatId) {
            return sendJson(res, 503, { error: 'Telegram is not configured on the server' });
        }

        const response = await fetch(`https://api.telegram.org/bot${token}/sendMessage`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({
                chat_id: chatId,
                text: 'Sour Bag DZ admin test notification. Telegram delivery is configured.'
            }),
            signal: AbortSignal.timeout(6000)
        });
        const result = await response.json();
        if (!response.ok || !result.ok) {
            console.error('Telegram test message was rejected:', result.description || response.status);
            return sendJson(res, 502, { error: 'Telegram rejected the test message; check the bot and chat configuration' });
        }

        return sendJson(res, 200, { success: true });
    } catch (error) {
        console.error('Telegram test message failed:', error.message);
        return sendJson(res, 502, { error: 'Could not deliver the Telegram test message' });
    }
};
