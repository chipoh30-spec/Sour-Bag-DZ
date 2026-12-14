const test = require('node:test');
const assert = require('node:assert/strict');
const { gramsPerPiece, approximatePieces, totalApproximatePieces } = require('../candy-piece-counts');

test('uses the requested per-candy piece weights and rounding rule', () => {
    assert.equal(gramsPerPiece('sour-belts'), 5);
    assert.equal(gramsPerPiece('gummy-bears'), 5);
    assert.equal(gramsPerPiece('cola-bottles'), 6);
    assert.equal(gramsPerPiece('marshmallow-puffs'), 5);
    assert.equal(gramsPerPiece('sour-rainbow-worms'), 8);
    assert.equal(gramsPerPiece('sour-watermelon-slices'), 4);
    assert.equal(approximatePieces('cola-bottles', 50), 8);
    assert.equal(approximatePieces('sour-watermelon-slices', 50), 13);
    assert.equal(approximatePieces('gummy-bears', 0), 0);
});

test('sums rounded approximate pieces across the mix', () => {
    assert.equal(totalApproximatePieces([
        { productId: 'sour-belts', grams: 50 },
        { productId: 'cola-bottles', grams: 100 }
    ]), 27);
    assert.equal(totalApproximatePieces([
        { product_id: 'sour-watermelon-slices', quantity_grams: 50 },
        { product_id: 'cola-bottles', quantity_grams: 50 }
    ], 'product_id', 'quantity_grams'), 21);
    assert.equal(totalApproximatePieces([
        { productId: 'unknown-candy', grams: 50 }
    ]), null);
});
