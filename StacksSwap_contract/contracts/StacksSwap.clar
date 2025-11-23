;; title: StacksSwap
;; version: 1.0.0
;; summary: AMM for synthetic BTC-STX bridging
;; description: An AMM that facilitates the synthetic bridging of BTC and STX,
;;              providing deep cross-chain liquidity for derivatives.

;; traits
;;

;; token definitions
;; Synthetic BTC token (sBTC representation)
(define-fungible-token synthetic-btc)

;; LP token for liquidity providers
(define-fungible-token lp-token)

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-enough-balance (err u101))
(define-constant err-invalid-amount (err u102))
(define-constant err-pool-empty (err u103))
(define-constant err-slippage-too-high (err u104))
(define-constant err-zero-liquidity (err u105))
(define-constant err-deadline-passed (err u106))
(define-constant err-insufficient-liquidity (err u107))
(define-constant err-transfer-failed (err u108))

;; Fee constants (in basis points, 1 bp = 0.01%)
(define-constant swap-fee u30) ;; 0.3% swap fee
(define-constant protocol-fee u5) ;; 0.05% protocol fee
(define-constant fee-denominator u10000)

;; Precision for calculations
(define-constant precision u1000000)

;; data vars
;; Pool reserves
(define-data-var stx-reserve uint u0)
(define-data-var sbtc-reserve uint u0)

;; Total LP tokens minted
(define-data-var total-lp-supply uint u0)

;; Protocol fee collector
(define-data-var protocol-fee-address principal contract-owner)

;; Accumulated protocol fees
(define-data-var accumulated-stx-fees uint u0)
(define-data-var accumulated-sbtc-fees uint u0)

;; Oracle price (BTC/STX rate, scaled by precision)
(define-data-var oracle-btc-stx-rate uint u50000000) ;; Default: 1 BTC = 50 STX

;; Pool status
(define-data-var pool-active bool true)

;; data maps
;; Track user positions for derivatives
(define-map user-positions
    principal
    {
        stx-deposited: uint,
        sbtc-deposited: uint,
        lp-tokens: uint,
        last-deposit-block: uint
    }
)

;; Derivative positions (synthetic long/short)
(define-map derivative-positions
    { user: principal, position-id: uint }
    {
        position-type: (string-ascii 5), ;; "long" or "short"
        collateral: uint,
        size: uint,
        entry-price: uint,
        liquidation-price: uint,
        is-open: bool
    }
)

;; User position counter
(define-map user-position-counter principal uint)

;; private functions (must be defined before public functions that use them)

;; Integer square root helper for fold iteration
(define-private (sqrt-newton-step (ignored uint) (state {n: uint, x: uint}))
    (let (
        (n (get n state))
        (x (get x state))
    )
        (if (is-eq x u0)
            state
            {n: n, x: (/ (+ x (/ n x)) u2)}
        )
    )
)

;; Integer square root (for initial LP calculation) using Newton's method with fold
(define-private (calculate-sqrt (n uint))
    (if (<= n u1)
        n
        (let (
            (initial-guess (/ (+ n u1) u2))
            ;; Run 20 iterations of Newton's method (sufficient for uint precision)
            (result (fold sqrt-newton-step
                (list u0 u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18 u19)
                {n: n, x: initial-guess}))
        )
            (get x result)
        )
    )
)

;; public functions

;; Initialize pool with initial liquidity
(define-public (initialize-pool (stx-amount uint) (sbtc-amount uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> stx-amount u0) err-invalid-amount)
        (asserts! (> sbtc-amount u0) err-invalid-amount)
        (asserts! (is-eq (var-get total-lp-supply) u0) err-pool-empty)

        ;; Transfer STX to contract
        (try! (stx-transfer? stx-amount tx-sender (as-contract tx-sender)))

        ;; Mint synthetic BTC to user first (simulating bridge deposit)
        (try! (ft-mint? synthetic-btc sbtc-amount tx-sender))

        ;; Transfer synthetic BTC to contract
        (try! (ft-transfer? synthetic-btc sbtc-amount tx-sender (as-contract tx-sender)))

        ;; Calculate initial LP tokens (geometric mean)
        (let ((initial-lp (calculate-sqrt (* stx-amount sbtc-amount))))
            ;; Update reserves
            (var-set stx-reserve stx-amount)
            (var-set sbtc-reserve sbtc-amount)

            ;; Mint LP tokens
            (try! (ft-mint? lp-token initial-lp tx-sender))
            (var-set total-lp-supply initial-lp)

            ;; Track position
            (map-set user-positions tx-sender {
                stx-deposited: stx-amount,
                sbtc-deposited: sbtc-amount,
                lp-tokens: initial-lp,
                last-deposit-block: stacks-block-height
            })

            (ok initial-lp)
        )
    )
)

;; Add liquidity to the pool
(define-public (add-liquidity (stx-amount uint) (min-lp-tokens uint))
    (let (
        (current-stx-reserve (var-get stx-reserve))
        (current-sbtc-reserve (var-get sbtc-reserve))
        (current-lp-supply (var-get total-lp-supply))
    )
        (asserts! (var-get pool-active) err-pool-empty)
        (asserts! (> stx-amount u0) err-invalid-amount)
        (asserts! (> current-lp-supply u0) err-pool-empty)

        ;; Calculate proportional sBTC needed
        (let (
            (sbtc-needed (/ (* stx-amount current-sbtc-reserve) current-stx-reserve))
            (lp-to-mint (/ (* stx-amount current-lp-supply) current-stx-reserve))
        )
            (asserts! (>= lp-to-mint min-lp-tokens) err-slippage-too-high)

            ;; Transfer STX
            (try! (stx-transfer? stx-amount tx-sender (as-contract tx-sender)))

            ;; Mint sBTC for user and transfer to pool
            (try! (ft-mint? synthetic-btc sbtc-needed tx-sender))
            (try! (ft-transfer? synthetic-btc sbtc-needed tx-sender (as-contract tx-sender)))

            ;; Update reserves
            (var-set stx-reserve (+ current-stx-reserve stx-amount))
            (var-set sbtc-reserve (+ current-sbtc-reserve sbtc-needed))

            ;; Mint LP tokens
            (try! (ft-mint? lp-token lp-to-mint tx-sender))
            (var-set total-lp-supply (+ current-lp-supply lp-to-mint))

            ;; Update user position
            (match (map-get? user-positions tx-sender)
                existing-position
                    (map-set user-positions tx-sender {
                        stx-deposited: (+ (get stx-deposited existing-position) stx-amount),
                        sbtc-deposited: (+ (get sbtc-deposited existing-position) sbtc-needed),
                        lp-tokens: (+ (get lp-tokens existing-position) lp-to-mint),
                        last-deposit-block: stacks-block-height
                    })
                (map-set user-positions tx-sender {
                    stx-deposited: stx-amount,
                    sbtc-deposited: sbtc-needed,
                    lp-tokens: lp-to-mint,
                    last-deposit-block: stacks-block-height
                })
            )

            (ok { lp-tokens: lp-to-mint, sbtc-deposited: sbtc-needed })
        )
    )
)

;; Remove liquidity from the pool
(define-public (remove-liquidity (lp-amount uint) (min-stx uint) (min-sbtc uint))
    (let (
        (current-stx-reserve (var-get stx-reserve))
        (current-sbtc-reserve (var-get sbtc-reserve))
        (current-lp-supply (var-get total-lp-supply))
    )
        (asserts! (> lp-amount u0) err-invalid-amount)
        (asserts! (> current-lp-supply u0) err-pool-empty)
        (asserts! (<= lp-amount (ft-get-balance lp-token tx-sender)) err-not-enough-balance)

        ;; Calculate proportional amounts to return
        (let (
            (stx-to-return (/ (* lp-amount current-stx-reserve) current-lp-supply))
            (sbtc-to-return (/ (* lp-amount current-sbtc-reserve) current-lp-supply))
        )
            (asserts! (>= stx-to-return min-stx) err-slippage-too-high)
            (asserts! (>= sbtc-to-return min-sbtc) err-slippage-too-high)

            ;; Burn LP tokens
            (try! (ft-burn? lp-token lp-amount tx-sender))
            (var-set total-lp-supply (- current-lp-supply lp-amount))

            ;; Transfer STX back
            (try! (as-contract (stx-transfer? stx-to-return tx-sender (unwrap-panic (element-at? (list tx-sender) u0)))))

            ;; Transfer sBTC back
            (try! (as-contract (ft-transfer? synthetic-btc sbtc-to-return tx-sender (unwrap-panic (element-at? (list tx-sender) u0)))))

            ;; Update reserves
            (var-set stx-reserve (- current-stx-reserve stx-to-return))
            (var-set sbtc-reserve (- current-sbtc-reserve sbtc-to-return))

            (ok { stx-returned: stx-to-return, sbtc-returned: sbtc-to-return })
        )
    )
)

;; Swap STX for synthetic BTC
(define-public (swap-stx-for-sbtc (stx-amount uint) (min-sbtc-out uint))
    (let (
        (current-stx-reserve (var-get stx-reserve))
        (current-sbtc-reserve (var-get sbtc-reserve))
    )
        (asserts! (var-get pool-active) err-pool-empty)
        (asserts! (> stx-amount u0) err-invalid-amount)
        (asserts! (> current-sbtc-reserve u0) err-pool-empty)

        ;; Calculate output using constant product formula with fees
        (let (
            (stx-with-fee (- stx-amount (/ (* stx-amount swap-fee) fee-denominator)))
            (numerator (* stx-with-fee current-sbtc-reserve))
            (denominator (+ current-stx-reserve stx-with-fee))
            (sbtc-out (/ numerator denominator))
            (protocol-fee-amount (/ (* stx-amount protocol-fee) fee-denominator))
        )
            (asserts! (>= sbtc-out min-sbtc-out) err-slippage-too-high)
            (asserts! (< sbtc-out current-sbtc-reserve) err-insufficient-liquidity)

            ;; Transfer STX to contract
            (try! (stx-transfer? stx-amount tx-sender (as-contract tx-sender)))

            ;; Transfer sBTC to user
            (try! (as-contract (ft-transfer? synthetic-btc sbtc-out tx-sender (unwrap-panic (element-at? (list tx-sender) u0)))))

            ;; Update reserves
            (var-set stx-reserve (+ current-stx-reserve stx-amount))
            (var-set sbtc-reserve (- current-sbtc-reserve sbtc-out))

            ;; Accumulate protocol fees
            (var-set accumulated-stx-fees (+ (var-get accumulated-stx-fees) protocol-fee-amount))

            (ok { sbtc-received: sbtc-out, effective-price: (/ (* stx-amount precision) sbtc-out) })
        )
    )
)

;; Swap synthetic BTC for STX
(define-public (swap-sbtc-for-stx (sbtc-amount uint) (min-stx-out uint))
    (let (
        (current-stx-reserve (var-get stx-reserve))
        (current-sbtc-reserve (var-get sbtc-reserve))
    )
        (asserts! (var-get pool-active) err-pool-empty)
        (asserts! (> sbtc-amount u0) err-invalid-amount)
        (asserts! (> current-stx-reserve u0) err-pool-empty)

        ;; Calculate output using constant product formula with fees
        (let (
            (sbtc-with-fee (- sbtc-amount (/ (* sbtc-amount swap-fee) fee-denominator)))
            (numerator (* sbtc-with-fee current-stx-reserve))
            (denominator (+ current-sbtc-reserve sbtc-with-fee))
            (stx-out (/ numerator denominator))
            (protocol-fee-amount (/ (* sbtc-amount protocol-fee) fee-denominator))
        )
            (asserts! (>= stx-out min-stx-out) err-slippage-too-high)
            (asserts! (< stx-out current-stx-reserve) err-insufficient-liquidity)

            ;; Transfer sBTC to contract
            (try! (ft-transfer? synthetic-btc sbtc-amount tx-sender (as-contract tx-sender)))

            ;; Transfer STX to user
            (try! (as-contract (stx-transfer? stx-out tx-sender (unwrap-panic (element-at? (list tx-sender) u0)))))

            ;; Update reserves
            (var-set sbtc-reserve (+ current-sbtc-reserve sbtc-amount))
            (var-set stx-reserve (- current-stx-reserve stx-out))

            ;; Accumulate protocol fees
            (var-set accumulated-sbtc-fees (+ (var-get accumulated-sbtc-fees) protocol-fee-amount))

            (ok { stx-received: stx-out, effective-price: (/ (* sbtc-amount precision) stx-out) })
        )
    )
)

;; Open a derivative position (long or short)
(define-public (open-derivative-position (position-type (string-ascii 5)) (collateral uint) (leverage uint))
    (let (
        (current-price (var-get oracle-btc-stx-rate))
        (position-size (* collateral leverage))
        (user-counter (default-to u0 (map-get? user-position-counter tx-sender)))
        (new-position-id (+ user-counter u1))
    )
        (asserts! (var-get pool-active) err-pool-empty)
        (asserts! (> collateral u0) err-invalid-amount)
        (asserts! (or (is-eq position-type "long") (is-eq position-type "short")) err-invalid-amount)

        ;; Transfer collateral
        (try! (stx-transfer? collateral tx-sender (as-contract tx-sender)))

        ;; Calculate liquidation price (simplified: 20% move against position)
        (let (
            (liquidation-price
                (if (is-eq position-type "long")
                    (/ (* current-price u80) u100)
                    (/ (* current-price u120) u100)
                )
            )
        )
            ;; Create position
            (map-set derivative-positions
                { user: tx-sender, position-id: new-position-id }
                {
                    position-type: position-type,
                    collateral: collateral,
                    size: position-size,
                    entry-price: current-price,
                    liquidation-price: liquidation-price,
                    is-open: true
                }
            )

            ;; Update counter
            (map-set user-position-counter tx-sender new-position-id)

            (ok { position-id: new-position-id, entry-price: current-price, liquidation-price: liquidation-price })
        )
    )
)

;; Close a derivative position
(define-public (close-derivative-position (position-id uint))
    (let (
        (position (unwrap! (map-get? derivative-positions { user: tx-sender, position-id: position-id }) err-invalid-amount))
        (current-price (var-get oracle-btc-stx-rate))
    )
        (asserts! (get is-open position) err-invalid-amount)

        ;; Calculate PnL
        (let (
            (entry-price (get entry-price position))
            (collateral (get collateral position))
            (size (get size position))
            (is-long (is-eq (get position-type position) "long"))
            (price-diff (if (> current-price entry-price)
                            (- current-price entry-price)
                            (- entry-price current-price)))
            (pnl-ratio (/ (* price-diff precision) entry-price))
            (pnl-amount (/ (* size pnl-ratio) precision))
            (is-profit (if is-long (> current-price entry-price) (< current-price entry-price)))
            (final-amount (if is-profit (+ collateral pnl-amount)
                             (if (> collateral pnl-amount) (- collateral pnl-amount) u0)))
        )
            ;; Close position
            (map-set derivative-positions
                { user: tx-sender, position-id: position-id }
                (merge position { is-open: false })
            )

            ;; Return funds
            (if (> final-amount u0)
                (try! (as-contract (stx-transfer? final-amount tx-sender (unwrap-panic (element-at? (list tx-sender) u0)))))
                true
            )

            (ok { pnl: pnl-amount, is-profit: is-profit, amount-returned: final-amount })
        )
    )
)

;; Mint synthetic BTC (simulating bridge deposit)
(define-public (mint-sbtc (amount uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> amount u0) err-invalid-amount)
        (ft-mint? synthetic-btc amount tx-sender)
    )
)

;; Update oracle price (owner only)
(define-public (update-oracle-price (new-price uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> new-price u0) err-invalid-amount)
        (var-set oracle-btc-stx-rate new-price)
        (ok new-price)
    )
)

;; Withdraw protocol fees
(define-public (withdraw-protocol-fees)
    (let (
        (stx-fees (var-get accumulated-stx-fees))
        (sbtc-fees (var-get accumulated-sbtc-fees))
        (fee-recipient (var-get protocol-fee-address))
    )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)

        (if (> stx-fees u0)
            (begin
                (try! (as-contract (stx-transfer? stx-fees tx-sender fee-recipient)))
                (var-set accumulated-stx-fees u0)
            )
            true
        )

        (if (> sbtc-fees u0)
            (begin
                (try! (as-contract (ft-transfer? synthetic-btc sbtc-fees tx-sender fee-recipient)))
                (var-set accumulated-sbtc-fees u0)
            )
            true
        )

        (ok { stx-withdrawn: stx-fees, sbtc-withdrawn: sbtc-fees })
    )
)

;; Toggle pool active status
(define-public (set-pool-active (active bool))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (var-set pool-active active)
        (ok active)
    )
)

;; read only functions

;; Get pool reserves
(define-read-only (get-pool-reserves)
    {
        stx-reserve: (var-get stx-reserve),
        sbtc-reserve: (var-get sbtc-reserve),
        total-lp-supply: (var-get total-lp-supply)
    }
)

;; Get current price
(define-read-only (get-current-price)
    (let (
        (stx-res (var-get stx-reserve))
        (sbtc-res (var-get sbtc-reserve))
    )
        (if (> sbtc-res u0)
            (ok (/ (* stx-res precision) sbtc-res))
            err-pool-empty
        )
    )
)

;; Calculate swap output
(define-read-only (get-swap-quote (input-amount uint) (is-stx-to-sbtc bool))
    (let (
        (current-stx-reserve (var-get stx-reserve))
        (current-sbtc-reserve (var-get sbtc-reserve))
    )
        (if is-stx-to-sbtc
            (let (
                (input-with-fee (- input-amount (/ (* input-amount swap-fee) fee-denominator)))
                (numerator (* input-with-fee current-sbtc-reserve))
                (denominator (+ current-stx-reserve input-with-fee))
            )
                (ok (/ numerator denominator))
            )
            (let (
                (input-with-fee (- input-amount (/ (* input-amount swap-fee) fee-denominator)))
                (numerator (* input-with-fee current-stx-reserve))
                (denominator (+ current-sbtc-reserve input-with-fee))
            )
                (ok (/ numerator denominator))
            )
        )
    )
)

;; Get user position
(define-read-only (get-user-position (user principal))
    (map-get? user-positions user)
)

;; Get derivative position
(define-read-only (get-derivative-position (user principal) (position-id uint))
    (map-get? derivative-positions { user: user, position-id: position-id })
)

;; Get oracle price
(define-read-only (get-oracle-price)
    (var-get oracle-btc-stx-rate)
)

;; Get accumulated fees
(define-read-only (get-accumulated-fees)
    {
        stx-fees: (var-get accumulated-stx-fees),
        sbtc-fees: (var-get accumulated-sbtc-fees)
    }
)

;; Check if pool is active
(define-read-only (is-pool-active)
    (var-get pool-active)
)

;; Get LP token balance
(define-read-only (get-lp-balance (user principal))
    (ft-get-balance lp-token user)
)

;; Get sBTC balance
(define-read-only (get-sbtc-balance (user principal))
    (ft-get-balance synthetic-btc user)
)
