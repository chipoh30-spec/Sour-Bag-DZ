(function (root, factory) {
    const pieceCounts = factory();
    if (typeof module !== 'undefined' && module.exports) {
        module.exports = pieceCounts;
    }
    root.SourBagPieceCounts = pieceCounts;
}(globalThis, function () {
    const GRAMS_PER_PIECE = Object.freeze({
        'sour-belts': 5,
        'gummy-bears': 5,
        'cola-bottles': 6,
        'marshmallow-puffs': 5,
        'sour-rainbow-worms': 8,
        'sour-watermelon-slices': 4
    });

    function gramsPerPiece(productId) {
        return GRAMS_PER_PIECE[productId] || null;
    }

    function approximatePieces(productId, selectedGrams) {
        const pieceWeight = gramsPerPiece(productId);
        if (!pieceWeight || !Number.isFinite(selectedGrams) || selectedGrams < 0) {
            return null;
        }
        return Math.round(selectedGrams / pieceWeight);
    }

    function totalApproximatePieces(items, productIdKey = 'productId', gramsKey = 'grams') {
        if (!Array.isArray(items)) {
            return null;
        }

        let total = 0;
        for (const item of items) {
            if (!item || typeof item !== 'object') {
                return null;
            }
            const count = approximatePieces(item[productIdKey], Number(item[gramsKey]));
            if (count === null) {
                return null;
            }
            total += count;
        }
        return total;
    }

    return Object.freeze({ gramsPerPiece, approximatePieces, totalApproximatePieces });
}));
