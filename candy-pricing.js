(function (root, factory) {
    const pricing = factory();
    if (typeof module !== 'undefined' && module.exports) {
        module.exports = pricing;
    }
    root.SourBagPricing = pricing;
}(globalThis, function () {
    const PRICE_PER_KG = Object.freeze({
        'sour-belts': 900,
        'gummy-bears': 1500,
        'cola-bottles': 1500,
        'marshmallow-puffs': 1500,
        'sour-rainbow-worms': 1500,
        'sour-watermelon-slices': 1500
    });

    function pricePerKg(productId) {
        return Object.prototype.hasOwnProperty.call(PRICE_PER_KG, productId)
            ? PRICE_PER_KG[productId]
            : null;
    }

    return Object.freeze({
        pricePerKg,
        pricePerGram: productId => {
            const price = pricePerKg(productId);
            return price === null ? null : price / 1000;
        },
        priceForGrams: (productId, grams) => {
            const price = pricePerKg(productId);
            if (price === null || !Number.isInteger(grams) || grams < 0 || grams % 50 !== 0) {
                return null;
            }
            return Math.round((grams / 1000) * price * 10) / 10;
        }
    });
}));
