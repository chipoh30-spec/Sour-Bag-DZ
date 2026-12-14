const test = require('node:test');
const assert = require('node:assert/strict');
const { pricePerKg, pricePerGram, priceForGrams } = require('../candy-pricing');

test('applies each candy per-kg rate to 50g steps', () => {
    assert.equal(pricePerKg('sour-belts'), 900);
    assert.equal(pricePerGram('sour-belts'), 0.9);
    assert.equal(priceForGrams('sour-belts', 50), 45);

    for (const productId of [
        'gummy-bears',
        'cola-bottles',
        'marshmallow-puffs',
        'sour-rainbow-worms',
        'sour-watermelon-slices'
    ]) {
        assert.equal(pricePerKg(productId), 1500);
        assert.equal(pricePerGram(productId), 1.5);
        assert.equal(priceForGrams(productId, 50), 75);
    }

    assert.equal(priceForGrams('sour-belts', 300), 270);
    assert.equal(priceForGrams('gummy-bears', 300), 450);
    assert.equal(priceForGrams('sour-belts', 325), null);
});

test('sums mixed-candy prices using each selected candy rate', () => {
    const items = [
        { productId: 'sour-belts', grams: 100 },
        { productId: 'gummy-bears', grams: 200 }
    ];
    const subtotal = items.reduce(
        (total, item) => total + priceForGrams(item.productId, item.grams),
        0
    );
    assert.equal(subtotal, 390);
});
