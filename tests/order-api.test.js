const test = require('node:test');
const assert = require('node:assert/strict');
const { validateOrder } = require('../api/orders');
const { getOrderFilters } = require('../server/admin-orders');
const { validateStatusUpdate, validateDeleteBody } = require('../api/admin/order');

const validOrder = {
    idempotencyKey: 'fe8f9cf5-6317-4a9f-aaf5-bcd87f3502dd',
    customer: {
        name: '  Test Customer ',
        phone: '+213 550 12 34 56',
        wilayaCode: '16',
        commune: 'Kouba',
        address: 'Street 12, Building 4'
    },
    deliveryMode: 'domicile',
    items: [{ productId: 'sour-rainbow-worms', grams: 300 }]
};

test('validates and normalizes a customer order without accepting client totals', () => {
    const result = validateOrder({
        ...validOrder,
        total: 1,
        deliveryFee: 0,
        items: validOrder.items
    });

    assert.equal(result.customer.name, 'Test Customer');
    assert.equal(result.customer.phone, '0550123456');
    assert.deepEqual(result.items, validOrder.items);
    assert.equal(Object.hasOwn(result, 'total'), false);
    assert.equal(Object.hasOwn(result, 'deliveryFee'), false);
});

test('rejects invalid phones, delivery details, and product quantities', () => {
    assert.equal(validateOrder({ ...validOrder, customer: { ...validOrder.customer, phone: '0123456789' } }), null);
    assert.equal(validateOrder({ ...validOrder, customer: { ...validOrder.customer, address: 'abc' } }), null);
    assert.equal(validateOrder({ ...validOrder, items: [{ productId: 'sour-rainbow-worms', grams: 325 }] }), null);
    assert.equal(validateOrder({ ...validOrder, deliveryMode: 'courier' }), null);
});

test('allows free Tipaza University delivery only for Tipaza orders', () => {
    const tipazaOrder = {
        ...validOrder,
        customer: { ...validOrder.customer, wilayaCode: '42' },
        deliveryMode: 'tipaza_university'
    };

    assert.equal(validateOrder(tipazaOrder).deliveryMode, 'tipaza_university');
    assert.equal(validateOrder({
        ...tipazaOrder,
        customer: { ...tipazaOrder.customer, wilayaCode: '16' }
    }), null);
});

test('builds bounded admin date and status filters', () => {
    const result = getOrderFilters(new URLSearchParams({
        status: 'DELIVERED',
        wilaya: '16',
        from: '2026-01-01',
        to: '2026-01-31',
        q: 'SBDZ-1000'
    }));

    assert.equal(result.error, undefined);
    assert.match(result.filters.get('and'), /created_at\.gte\.2026-01-01/);
    assert.match(result.filters.get('and'), /created_at\.lt\.2026-02-01/);
    assert.equal(result.filters.get('status'), 'eq.DELIVERED');
    assert.equal(result.filters.get('wilaya_code'), 'eq.16');
    assert.match(result.filters.get('or'), /SBDZ-1000/);
});

test('accepts COD paid state independently from status', () => {
    const orderId = 'fe8f9cf5-6317-4a9f-aaf5-bcd87f3502dd';
    assert.equal(validateStatusUpdate({ orderId, status: 'SHIPPED', codPaid: true }), true);
    assert.equal(validateStatusUpdate({ orderId, status: 'DELIVERED', codPaid: false }), true);
    assert.equal(validateStatusUpdate({ orderId, status: 'UNKNOWN', codPaid: true }), false);
});

test('validates completed-order deletion identifiers', () => {
    const orderId = 'fe8f9cf5-6317-4a9f-aaf5-bcd87f3502dd';
    assert.equal(validateDeleteBody({ orderId }), true);
    assert.equal(validateDeleteBody({ orderId: 'not-a-uuid' }), false);
});

test('rejects malformed admin filter values', () => {
    assert.equal(getOrderFilters(new URLSearchParams({ status: 'UNKNOWN' })).error, 'Invalid order status filter');
    assert.equal(getOrderFilters(new URLSearchParams({ from: '2026-02-31' })).error, 'Invalid date filter');
});
