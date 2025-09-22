
;; title: BTCStacksBridge
;; version: 1.0.0
;; summary: Cross-chain AMM liquidity pool bridging Bitcoin and STX tokens
;; description: A decentralized automated market maker (AMM) that enables seamless
;;              cross-chain trading between Bitcoin (via wrapped BTC) and STX tokens

;; traits
(define-trait sip-010-trait
  (
    (transfer (uint principal principal (optional (buff 34))) (response bool uint))
    (get-name () (response (string-ascii 32) uint))
    (get-symbol () (response (string-ascii 32) uint))
    (get-decimals () (response uint uint))
    (get-balance (principal) (response uint uint))
    (get-total-supply () (response uint uint))
    (get-token-uri () (response (optional (string-utf8 256)) uint))
  )
)

;; token definitions
;; Note: In a real implementation, these would be references to actual token contracts
;; For this example, we'll use principal addresses to represent token contracts

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-AUTHORIZED (err u101))
(define-constant ERR-INVALID-AMOUNT (err u102))
(define-constant ERR-INSUFFICIENT-BALANCE (err u103))
(define-constant ERR-INSUFFICIENT-LIQUIDITY (err u104))
(define-constant ERR-SLIPPAGE-TOO-HIGH (err u105))
(define-constant ERR-POOL-EXISTS (err u106))
(define-constant ERR-POOL-NOT-FOUND (err u107))
(define-constant ERR-INVALID-TOKEN (err u108))
(define-constant ERR-BRIDGE-PAUSED (err u109))
(define-constant ERR-INVALID-RECIPIENT (err u110))

;; Minimum liquidity to prevent division by zero
(define-constant MINIMUM-LIQUIDITY u1000)

;; Fee rate (0.3% = 3/1000)
(define-constant FEE-RATE-NUM u3)
(define-constant FEE-RATE-DEN u1000)

;; data vars
(define-data-var contract-owner principal CONTRACT-OWNER)
(define-data-var bridge-paused bool false)
(define-data-var total-pools uint u0)

;; data maps
;; Pool information for token pairs
(define-map pools
  { token-a: principal, token-b: principal }
  {
    reserve-a: uint,
    reserve-b: uint,
    total-supply: uint,
    last-block: uint
  }
)

;; LP token balances for each user in each pool
(define-map lp-balances
  { pool-id: { token-a: principal, token-b: principal }, user: principal }
  uint
)

;; User shares in pools
(define-map user-pool-shares
  { user: principal, token-a: principal, token-b: principal }
  uint
)

;; Bridge transaction tracking
(define-map bridge-transactions
  uint
  {
    from-chain: (string-ascii 10),
    to-chain: (string-ascii 10),
    amount: uint,
    token: principal,
    recipient: principal,
    status: (string-ascii 20),
    timestamp: uint
  }
)

(define-data-var next-bridge-tx-id uint u1)

;; Authorized bridge operators
(define-map bridge-operators principal bool)

;; private functions

;; Calculate square root using a simple approximation method
(define-private (get-sqrt (n uint))
  (if (<= n u1)
    n
    (if (<= n u4)
      u2
      (if (<= n u9)
        u3
        (if (<= n u16)
          u4
          (if (<= n u25)
            u5
            (if (<= n u36)
              u6
              (if (<= n u49)
                u7
                (if (<= n u64)
                  u8
                  (if (<= n u81)
                    u9
                    (if (<= n u100)
                      u10
                      ;; For larger numbers, use a simple approximation: n/10 + 5
                      (+ (/ n u10) u5)
                    )
                  )
                )
              )
            )
          )
        )
      )
    )
  )
)

;; Calculate amount out with fees using constant product formula (x * y = k)
(define-private (get-amount-out (amount-in uint) (reserve-in uint) (reserve-out uint))
  (if (or (is-eq amount-in u0) (is-eq reserve-in u0) (is-eq reserve-out u0))
    u0
    (let
      (
        ;; Apply fee (0.3%)
        (amount-in-with-fee (- amount-in (/ (* amount-in FEE-RATE-NUM) FEE-RATE-DEN)))
        (numerator (* amount-in-with-fee reserve-out))
        (denominator (+ reserve-in amount-in-with-fee))
      )
      (/ numerator denominator)
    )
  )
)

;; public functions

;; Pool Management Functions

;; Create a new liquidity pool for a token pair
(define-public (create-pool (token-a principal) (token-b principal) (amount-a uint) (amount-b uint))
  (let
    (
      (pool-key { token-a: token-a, token-b: token-b })
      (pool-exists (is-some (map-get? pools pool-key)))
    )
    (asserts! (not pool-exists) ERR-POOL-EXISTS)
    (asserts! (> amount-a u0) ERR-INVALID-AMOUNT)
    (asserts! (> amount-b u0) ERR-INVALID-AMOUNT)
    (asserts! (not (is-eq token-a token-b)) ERR-INVALID-TOKEN)

    ;; Calculate initial LP tokens (geometric mean)
    (let ((initial-liquidity (get-sqrt (* amount-a amount-b))))
      (asserts! (>= initial-liquidity MINIMUM-LIQUIDITY) ERR-INSUFFICIENT-LIQUIDITY)

      ;; Create the pool
      (map-set pools pool-key
        {
          reserve-a: amount-a,
          reserve-b: amount-b,
          total-supply: initial-liquidity,
          last-block: block-height
        })

      ;; Mint LP tokens to user (subtract minimum liquidity)
      (map-set lp-balances
        { pool-id: pool-key, user: tx-sender }
        (- initial-liquidity MINIMUM-LIQUIDITY))

      ;; Update total pools counter
      (var-set total-pools (+ (var-get total-pools) u1))

      (ok initial-liquidity)
    )
  )
)

;; Add liquidity to an existing pool
(define-public (add-liquidity (token-a principal) (token-b principal) (amount-a uint) (amount-b uint) (min-lp-tokens uint))
  (let
    (
      (pool-key { token-a: token-a, token-b: token-b })
      (pool-data (unwrap! (map-get? pools pool-key) ERR-POOL-NOT-FOUND))
      (reserve-a (get reserve-a pool-data))
      (reserve-b (get reserve-b pool-data))
      (total-supply (get total-supply pool-data))
    )
    (asserts! (> amount-a u0) ERR-INVALID-AMOUNT)
    (asserts! (> amount-b u0) ERR-INVALID-AMOUNT)

    ;; Calculate LP tokens to mint
    (let
      (
        (lp-tokens-a (/ (* amount-a total-supply) reserve-a))
        (lp-tokens-b (/ (* amount-b total-supply) reserve-b))
        (lp-tokens (if (<= lp-tokens-a lp-tokens-b) lp-tokens-a lp-tokens-b))
      )
      (asserts! (>= lp-tokens min-lp-tokens) ERR-SLIPPAGE-TOO-HIGH)

      ;; Update pool reserves
      (map-set pools pool-key
        {
          reserve-a: (+ reserve-a amount-a),
          reserve-b: (+ reserve-b amount-b),
          total-supply: (+ total-supply lp-tokens),
          last-block: block-height
        })

      ;; Update user LP balance
      (let ((current-balance (default-to u0 (map-get? lp-balances { pool-id: pool-key, user: tx-sender }))))
        (map-set lp-balances
          { pool-id: pool-key, user: tx-sender }
          (+ current-balance lp-tokens))
      )

      (ok lp-tokens)
    )
  )
)

;; Remove liquidity from a pool
(define-public (remove-liquidity (token-a principal) (token-b principal) (lp-tokens uint) (min-amount-a uint) (min-amount-b uint))
  (let
    (
      (pool-key { token-a: token-a, token-b: token-b })
      (pool-data (unwrap! (map-get? pools pool-key) ERR-POOL-NOT-FOUND))
      (user-balance (default-to u0 (map-get? lp-balances { pool-id: pool-key, user: tx-sender })))
      (reserve-a (get reserve-a pool-data))
      (reserve-b (get reserve-b pool-data))
      (total-supply (get total-supply pool-data))
    )
    (asserts! (> lp-tokens u0) ERR-INVALID-AMOUNT)
    (asserts! (>= user-balance lp-tokens) ERR-INSUFFICIENT-BALANCE)

    ;; Calculate amounts to return
    (let
      (
        (amount-a (/ (* lp-tokens reserve-a) total-supply))
        (amount-b (/ (* lp-tokens reserve-b) total-supply))
      )
      (asserts! (>= amount-a min-amount-a) ERR-SLIPPAGE-TOO-HIGH)
      (asserts! (>= amount-b min-amount-b) ERR-SLIPPAGE-TOO-HIGH)

      ;; Update pool reserves
      (map-set pools pool-key
        {
          reserve-a: (- reserve-a amount-a),
          reserve-b: (- reserve-b amount-b),
          total-supply: (- total-supply lp-tokens),
          last-block: block-height
        })

      ;; Update user LP balance
      (map-set lp-balances
        { pool-id: pool-key, user: tx-sender }
        (- user-balance lp-tokens))

      (ok { amount-a: amount-a, amount-b: amount-b })
    )
  )
)

;; Token Swap Functions

;; Swap exact amount of token A for token B
(define-public (swap-exact-tokens-for-tokens (token-in principal) (token-out principal) (amount-in uint) (min-amount-out uint))
  (let
    (
      (pool-key { token-a: token-in, token-b: token-out })
      (reverse-pool-key { token-a: token-out, token-b: token-in })
      (pool-data-option (map-get? pools pool-key))
      (reverse-pool-data-option (map-get? pools reverse-pool-key))
    )
    (asserts! (not (var-get bridge-paused)) ERR-BRIDGE-PAUSED)
    (asserts! (> amount-in u0) ERR-INVALID-AMOUNT)

    (match pool-data-option
      pool-data
      ;; Pool exists with token-in as token-a
      (let
        (
          (reserve-in (get reserve-a pool-data))
          (reserve-out (get reserve-b pool-data))
          (amount-out (get-amount-out amount-in reserve-in reserve-out))
        )
        (asserts! (>= amount-out min-amount-out) ERR-SLIPPAGE-TOO-HIGH)
        (asserts! (> reserve-out amount-out) ERR-INSUFFICIENT-LIQUIDITY)

        ;; Update pool reserves
        (map-set pools pool-key
          {
            reserve-a: (+ reserve-in amount-in),
            reserve-b: (- reserve-out amount-out),
            total-supply: (get total-supply pool-data),
            last-block: block-height
          })

        (ok amount-out)
      )
      ;; Check reverse pool
      (match reverse-pool-data-option
        reverse-pool-data
        ;; Pool exists with token-in as token-b
        (let
          (
            (reserve-in (get reserve-b reverse-pool-data))
            (reserve-out (get reserve-a reverse-pool-data))
            (amount-out (get-amount-out amount-in reserve-in reserve-out))
          )
          (asserts! (>= amount-out min-amount-out) ERR-SLIPPAGE-TOO-HIGH)
          (asserts! (> reserve-out amount-out) ERR-INSUFFICIENT-LIQUIDITY)

          ;; Update pool reserves
          (map-set pools reverse-pool-key
            {
              reserve-a: (- reserve-out amount-out),
              reserve-b: (+ reserve-in amount-in),
              total-supply: (get total-supply reverse-pool-data),
              last-block: block-height
            })

          (ok amount-out)
        )
        ;; No pool found
        ERR-POOL-NOT-FOUND
      )
    )
  )
)

;; Bridge Functions

;; Initiate a cross-chain bridge transaction
(define-public (initiate-bridge (token principal) (amount uint) (to-chain (string-ascii 10)) (recipient principal))
  (let
    (
      (bridge-tx-id (var-get next-bridge-tx-id))
    )
    (asserts! (not (var-get bridge-paused)) ERR-BRIDGE-PAUSED)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (not (is-eq recipient tx-sender)) ERR-INVALID-RECIPIENT)

    ;; Record bridge transaction
    (map-set bridge-transactions bridge-tx-id
      {
        from-chain: "stacks",
        to-chain: to-chain,
        amount: amount,
        token: token,
        recipient: recipient,
        status: "pending",
        timestamp: block-height
      })

    ;; Increment transaction ID
    (var-set next-bridge-tx-id (+ bridge-tx-id u1))

    (ok bridge-tx-id)
  )
)

;; Complete a bridge transaction (for authorized operators)
(define-public (complete-bridge (bridge-tx-id uint))
  (let
    (
      (bridge-tx (unwrap! (map-get? bridge-transactions bridge-tx-id) ERR-POOL-NOT-FOUND))
    )
    (asserts! (is-authorized-operator tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status bridge-tx) "pending") ERR-NOT-AUTHORIZED)

    ;; Update transaction status
    (map-set bridge-transactions bridge-tx-id
      (merge bridge-tx { status: "completed" }))

    (ok true)
  )
)

;; Administrative Functions

;; Set bridge pause status (owner only)
(define-public (set-bridge-paused (paused bool))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-OWNER-ONLY)
    (var-set bridge-paused paused)
    (ok true)
  )
)

;; Add authorized bridge operator (owner only)
(define-public (add-bridge-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-OWNER-ONLY)
    (map-set bridge-operators operator true)
    (ok true)
  )
)

;; Remove authorized bridge operator (owner only)
(define-public (remove-bridge-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-OWNER-ONLY)
    (map-delete bridge-operators operator)
    (ok true)
  )
)

;; Transfer contract ownership (current owner only)
(define-public (transfer-ownership (new-owner principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-OWNER-ONLY)
    (var-set contract-owner new-owner)
    (ok true)
  )
)

;; read only functions

;; Get pool information
(define-read-only (get-pool (token-a principal) (token-b principal))
  (map-get? pools { token-a: token-a, token-b: token-b })
)

;; Get user LP balance for a specific pool
(define-read-only (get-lp-balance (token-a principal) (token-b principal) (user principal))
  (default-to u0 (map-get? lp-balances { pool-id: { token-a: token-a, token-b: token-b }, user: user }))
)

;; Get amount out for a given amount in (without fees initially)
(define-read-only (get-amount-out-preview (amount-in uint) (reserve-in uint) (reserve-out uint))
  (if (or (is-eq amount-in u0) (is-eq reserve-in u0) (is-eq reserve-out u0))
    u0
    (let
      (
        (amount-in-with-fee (- amount-in (/ (* amount-in FEE-RATE-NUM) FEE-RATE-DEN)))
        (numerator (* amount-in-with-fee reserve-out))
        (denominator (+ reserve-in amount-in-with-fee))
      )
      (/ numerator denominator)
    )
  )
)

;; Check if a user is an authorized bridge operator
(define-read-only (is-authorized-operator (user principal))
  (default-to false (map-get? bridge-operators user))
)

;; Get bridge transaction details
(define-read-only (get-bridge-transaction (bridge-tx-id uint))
  (map-get? bridge-transactions bridge-tx-id)
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (var-get contract-owner)
)

;; Check if bridge is paused
(define-read-only (is-bridge-paused)
  (var-get bridge-paused)
)

;; Get total number of pools
(define-read-only (get-total-pools)
  (var-get total-pools)
)

;; Get next bridge transaction ID
(define-read-only (get-next-bridge-tx-id)
  (var-get next-bridge-tx-id)
)
