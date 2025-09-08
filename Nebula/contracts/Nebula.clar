;; Nebula DEX - Automated Market Maker
;; A comprehensive AMM with liquidity pools, token swapping, and LP rewards

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INSUFFICIENT-BALANCE (err u101))
(define-constant ERR-INSUFFICIENT-LIQUIDITY (err u102))
(define-constant ERR-SLIPPAGE-TOO-HIGH (err u103))
(define-constant ERR-POOL-NOT-EXISTS (err u104))
(define-constant ERR-POOL-ALREADY-EXISTS (err u105))
(define-constant ERR-INVALID-AMOUNT (err u106))
(define-constant ERR-MATH-ERROR (err u107))
(define-constant ERR-INVALID-TOKEN (err u108))
(define-constant ERR-ZERO-LIQUIDITY (err u109))

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant FEE-RATE u30) ;; 0.3% fee (30/10000)
(define-constant FEE-DENOMINATOR u10000)
(define-constant MIN-LIQUIDITY u1000) ;; Minimum liquidity to prevent division by zero

;; Data structures
(define-map pools
  {
    token-a: principal,
    token-b: principal
  }
  {
    reserve-a: uint,
    reserve-b: uint,
    lp-token: principal,
    total-supply: uint,
    fee-to: (optional principal)
  }
)

(define-map user-lp-balances
  {
    user: principal,
    token-a: principal,
    token-b: principal
  }
  uint
)

(define-map pool-fees
  {
    token-a: principal,
    token-b: principal
  }
  {
    fee-a: uint,
    fee-b: uint
  }
)

;; Data variables
(define-data-var protocol-fee-rate uint u5) ;; 0.05% protocol fee (5/10000)
(define-data-var fee-recipient principal CONTRACT-OWNER)

;; Private helper functions

;; Sort token addresses to ensure consistent pool addressing
(define-private (sort-tokens (token-a principal) (token-b principal))
  (if (< (principal-hash token-a) (principal-hash token-b))
    { token-a: token-a, token-b: token-b }
    { token-a: token-b, token-b: token-a }
  )
)

;; Simple hash function for principal comparison
(define-private (principal-hash (p principal))
  (len (unwrap-panic (to-consensus-buff? p)))
)

;; Calculate minimum of two values
(define-private (min (a uint) (b uint))
  (if (< a b) a b)
)

;; Calculate geometric mean without square root (using approximation)
(define-private (geometric-mean-approx (a uint) (b uint))
  (/ (+ a b) u2)
)

;; Calculate optimal liquidity amounts
(define-private (calculate-liquidity-amounts (reserve-a uint) (reserve-b uint) (amount-a uint) (amount-b uint))
  (if (and (is-eq reserve-a u0) (is-eq reserve-b u0))
    { amount-a: amount-a, amount-b: amount-b }
    (let (
      (amount-b-optimal (/ (* amount-a reserve-b) reserve-a))
      (amount-a-optimal (/ (* amount-b reserve-a) reserve-b))
    )
      (if (<= amount-b-optimal amount-b)
        { amount-a: amount-a, amount-b: amount-b-optimal }
        { amount-a: amount-a-optimal, amount-b: amount-b }
      )
    )
  )
)

;; Calculate swap output using constant product formula with fees
(define-private (calculate-swap-output (amount-in uint) (reserve-in uint) (reserve-out uint))
  (let (
    (amount-in-with-fee (- amount-in (/ (* amount-in FEE-RATE) FEE-DENOMINATOR)))
    (numerator (* amount-in-with-fee reserve-out))
    (denominator (+ reserve-in amount-in-with-fee))
  )
    (if (is-eq denominator u0)
      u0
      (/ numerator denominator)
    )
  )
)

;; Public functions

;; Create a new liquidity pool
(define-public (create-pool (token-a principal) (token-b principal))
  (let (
    (sorted (sort-tokens token-a token-b))
    (pool-key { token-a: (get token-a sorted), token-b: (get token-b sorted) })
  )
    (asserts! (not (is-eq token-a token-b)) ERR-INVALID-TOKEN)
    (asserts! (is-none (map-get? pools pool-key)) ERR-POOL-ALREADY-EXISTS)
    
    (map-set pools pool-key {
      reserve-a: u0,
      reserve-b: u0,
      lp-token: (as-contract tx-sender), ;; Simplified LP token representation
      total-supply: u0,
      fee-to: none
    })
    
    (map-set pool-fees pool-key {
      fee-a: u0,
      fee-b: u0
    })
    
    (ok true)
  )
)

;; Add liquidity to a pool
(define-public (add-liquidity 
  (token-a principal) 
  (token-b principal) 
  (amount-a uint) 
  (amount-b uint)
  (min-a uint)
  (min-b uint)
)
  (let (
    (sorted (sort-tokens token-a token-b))
    (pool-key { token-a: (get token-a sorted), token-b: (get token-b sorted) })
    (pool-data (unwrap! (map-get? pools pool-key) ERR-POOL-NOT-EXISTS))
    (reserve-a (get reserve-a pool-data))
    (reserve-b (get reserve-b pool-data))
    (total-supply (get total-supply pool-data))
    (actual-amounts (calculate-liquidity-amounts reserve-a reserve-b amount-a amount-b))
    (actual-a (get amount-a actual-amounts))
    (actual-b (get amount-b actual-amounts))
    (liquidity (if (is-eq total-supply u0)
                  ;; For initial liquidity, use geometric mean approximation minus minimum
                  (let ((initial-liquidity (geometric-mean-approx actual-a actual-b)))
                    (if (> initial-liquidity MIN-LIQUIDITY)
                      (- initial-liquidity MIN-LIQUIDITY)
                      MIN-LIQUIDITY))
                  ;; For subsequent liquidity, use proportional calculation
                  (min (/ (* actual-a total-supply) reserve-a)
                       (/ (* actual-b total-supply) reserve-b))
               ))
  )
    (asserts! (> actual-a u0) ERR-INVALID-AMOUNT)
    (asserts! (> actual-b u0) ERR-INVALID-AMOUNT)
    (asserts! (>= actual-a min-a) ERR-SLIPPAGE-TOO-HIGH)
    (asserts! (>= actual-b min-b) ERR-SLIPPAGE-TOO-HIGH)
    (asserts! (> liquidity u0) ERR-ZERO-LIQUIDITY)
    
    ;; Update reserves and total supply
    (map-set pools pool-key (merge pool-data {
      reserve-a: (+ reserve-a actual-a),
      reserve-b: (+ reserve-b actual-b),
      total-supply: (+ total-supply liquidity)
    }))
    
    ;; Update user LP balance
    (let ((current-balance (default-to u0 (map-get? user-lp-balances 
                                                   { user: tx-sender, 
                                                     token-a: (get token-a sorted), 
                                                     token-b: (get token-b sorted) }))))
      (map-set user-lp-balances 
               { user: tx-sender, token-a: (get token-a sorted), token-b: (get token-b sorted) }
               (+ current-balance liquidity))
    )
    
    (ok { liquidity: liquidity, amount-a: actual-a, amount-b: actual-b })
  )
)

;; Remove liquidity from a pool
(define-public (remove-liquidity 
  (token-a principal) 
  (token-b principal) 
  (liquidity uint)
  (min-a uint)
  (min-b uint)
)
  (let (
    (sorted (sort-tokens token-a token-b))
    (pool-key { token-a: (get token-a sorted), token-b: (get token-b sorted) })
    (pool-data (unwrap! (map-get? pools pool-key) ERR-POOL-NOT-EXISTS))
    (reserve-a (get reserve-a pool-data))
    (reserve-b (get reserve-b pool-data))
    (total-supply (get total-supply pool-data))
    (user-balance (default-to u0 (map-get? user-lp-balances 
                                          { user: tx-sender, 
                                            token-a: (get token-a sorted), 
                                            token-b: (get token-b sorted) })))
    (amount-a (/ (* liquidity reserve-a) total-supply))
    (amount-b (/ (* liquidity reserve-b) total-supply))
  )
    (asserts! (> liquidity u0) ERR-INVALID-AMOUNT)
    (asserts! (>= user-balance liquidity) ERR-INSUFFICIENT-BALANCE)
    (asserts! (>= amount-a min-a) ERR-SLIPPAGE-TOO-HIGH)
    (asserts! (>= amount-b min-b) ERR-SLIPPAGE-TOO-HIGH)
    (asserts! (> total-supply liquidity) ERR-INSUFFICIENT-LIQUIDITY)
    
    ;; Update reserves and total supply
    (map-set pools pool-key (merge pool-data {
      reserve-a: (- reserve-a amount-a),
      reserve-b: (- reserve-b amount-b),
      total-supply: (- total-supply liquidity)
    }))
    
    ;; Update user LP balance
    (map-set user-lp-balances 
             { user: tx-sender, token-a: (get token-a sorted), token-b: (get token-b sorted) }
             (- user-balance liquidity))
    
    (ok { amount-a: amount-a, amount-b: amount-b })
  )
)

;; Swap tokens
(define-public (swap-tokens 
  (token-in principal) 
  (token-out principal) 
  (amount-in uint) 
  (min-amount-out uint)
)
  (let (
    (sorted (sort-tokens token-in token-out))
    (pool-key { token-a: (get token-a sorted), token-b: (get token-b sorted) })
    (pool-data (unwrap! (map-get? pools pool-key) ERR-POOL-NOT-EXISTS))
    (is-token-a-in (is-eq token-in (get token-a sorted)))
    (reserve-in (if is-token-a-in (get reserve-a pool-data) (get reserve-b pool-data)))
    (reserve-out (if is-token-a-in (get reserve-b pool-data) (get reserve-a pool-data)))
    (amount-out (calculate-swap-output amount-in reserve-in reserve-out))
  )
    (asserts! (> amount-in u0) ERR-INVALID-AMOUNT)
    (asserts! (not (is-eq token-in token-out)) ERR-INVALID-TOKEN)
    (asserts! (>= amount-out min-amount-out) ERR-SLIPPAGE-TOO-HIGH)
    (asserts! (> reserve-out amount-out) ERR-INSUFFICIENT-LIQUIDITY)
    
    ;; Update reserves
    (if is-token-a-in
      (map-set pools pool-key (merge pool-data {
        reserve-a: (+ (get reserve-a pool-data) amount-in),
        reserve-b: (- (get reserve-b pool-data) amount-out)
      }))
      (map-set pools pool-key (merge pool-data {
        reserve-a: (- (get reserve-a pool-data) amount-out),
        reserve-b: (+ (get reserve-b pool-data) amount-in)
      }))
    )
    
    ;; Update fees
    (let ((protocol-fee (/ (* amount-in (var-get protocol-fee-rate)) FEE-DENOMINATOR))
          (current-fees (default-to {fee-a: u0, fee-b: u0} (map-get? pool-fees pool-key))))
      (if is-token-a-in
        (map-set pool-fees pool-key (merge current-fees {
          fee-a: (+ (get fee-a current-fees) protocol-fee)
        }))
        (map-set pool-fees pool-key (merge current-fees {
          fee-b: (+ (get fee-b current-fees) protocol-fee)
        }))
      )
    )
    
    (ok amount-out)
  )
)

;; Read-only functions

;; Get pool information
(define-read-only (get-pool (token-a principal) (token-b principal))
  (let (
    (sorted (sort-tokens token-a token-b))
    (pool-key { token-a: (get token-a sorted), token-b: (get token-b sorted) })
  )
    (map-get? pools pool-key)
  )
)

;; Get user LP balance
(define-read-only (get-user-lp-balance (user principal) (token-a principal) (token-b principal))
  (let (
    (sorted (sort-tokens token-a token-b))
  )
    (default-to u0 (map-get? user-lp-balances 
                            { user: user, 
                              token-a: (get token-a sorted), 
                              token-b: (get token-b sorted) }))
  )
)

;; Get swap quote
(define-read-only (get-swap-quote (token-in principal) (token-out principal) (amount-in uint))
  (let (
    (sorted (sort-tokens token-in token-out))
    (pool-key { token-a: (get token-a sorted), token-b: (get token-b sorted) })
    (pool-data (map-get? pools pool-key))
  )
    (match pool-data
      pool
      (let (
        (is-token-a-in (is-eq token-in (get token-a sorted)))
        (reserve-in (if is-token-a-in (get reserve-a pool) (get reserve-b pool)))
        (reserve-out (if is-token-a-in (get reserve-b pool) (get reserve-a pool)))
      )
        (some (calculate-swap-output amount-in reserve-in reserve-out))
      )
      none
    )
  )
)

;; Get pool fees
(define-read-only (get-pool-fees (token-a principal) (token-b principal))
  (let (
    (sorted (sort-tokens token-a token-b))
    (pool-key { token-a: (get token-a sorted), token-b: (get token-b sorted) })
  )
    (map-get? pool-fees pool-key)
  )
)

;; Admin functions

;; Set protocol fee rate (only owner)
(define-public (set-protocol-fee-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-rate u100) ERR-INVALID-AMOUNT) ;; Max 1% protocol fee
    (var-set protocol-fee-rate new-rate)
    (ok true)
  )
)

;; Set fee recipient (only owner)
(define-public (set-fee-recipient (new-recipient principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set fee-recipient new-recipient)
    (ok true)
  )
)

;; Collect protocol fees (only fee recipient)
(define-public (collect-protocol-fees (token-a principal) (token-b principal))
  (let (
    (sorted (sort-tokens token-a token-b))
    (pool-key { token-a: (get token-a sorted), token-b: (get token-b sorted) })
    (fees (default-to {fee-a: u0, fee-b: u0} (map-get? pool-fees pool-key)))
  )
    (asserts! (is-eq tx-sender (var-get fee-recipient)) ERR-NOT-AUTHORIZED)
    
    ;; Reset fees to zero
    (map-set pool-fees pool-key {fee-a: u0, fee-b: u0})
    
    (ok fees)
  )
)