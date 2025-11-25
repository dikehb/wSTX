;; Wrapped STX Token Bridge
;; Cross-chain asset wrapping protocol

(define-trait sip-010-trait
  (
    (transfer (uint principal principal (optional (buff 34))) (response bool uint))
    (get-name () (response (string-ascii 32) uint))
    (get-symbol () (response (string-ascii 10) uint))
    (get-decimals () (response uint uint))
    (get-balance (principal) (response uint uint))
    (get-total-supply () (response uint uint))
    (get-token-uri () (response (optional (string-utf8 256)) uint))
  )
)

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_FUNDS (err u101))
(define-constant ERR_INVALID_AMOUNT (err u102))
(define-constant ERR_BRIDGE_PAUSED (err u103))
(define-constant ERR_GUARDIAN_EXISTS (err u104))
(define-constant ERR_INVALID_GUARDIAN (err u105))
(define-constant ERR_INVALID_RECIPIENT (err u106))
(define-constant ERR_TX_REPLAY (err u107))

(define-fungible-token wrapped-stx u21000000000000)

(define-data-var token-name (string-ascii 32) "Wrapped Stacks")
(define-data-var token-symbol (string-ascii 10) "wSTX")
(define-data-var token-decimals uint u6)
(define-data-var token-uri (optional (string-utf8 256)) none)
(define-data-var bridge-active bool true)

(define-map bridge-guardians principal bool)
(define-map wrap-requests 
  { request-hash: (buff 32), target-chain: uint }
  { 
    requester: principal,
    destination-address: (buff 64),
    amount: uint,
    timestamp: uint,
    completed: bool
  }
)

(define-map mint-records
  { tx-hash: (buff 32), source-chain: uint }
  {
    recipient: principal,
    amount: uint,
    timestamp: uint,
    processed: bool
  }
)

(define-data-var nonce-tracker uint u0)

(define-private (is-valid-recipient (addr principal))
  (not (is-eq addr (as-contract tx-sender)))
)

(define-read-only (get-name)
  (ok (var-get token-name))
)

(define-read-only (get-symbol)
  (ok (var-get token-symbol))
)

(define-read-only (get-decimals)
  (ok (var-get token-decimals))
)

(define-read-only (get-balance (account principal))
  (ok (ft-get-balance wrapped-stx account))
)

(define-read-only (get-total-supply)
  (ok (ft-get-supply wrapped-stx))
)

(define-read-only (get-token-uri)
  (ok (var-get token-uri))
)

(define-read-only (is-guardian (address principal))
  (default-to false (map-get? bridge-guardians address))
)

(define-read-only (get-bridge-status)
  (ok (var-get bridge-active))
)

(define-read-only (get-wrap-request (request-hash (buff 32)) (target-chain uint))
  (map-get? wrap-requests { request-hash: request-hash, target-chain: target-chain })
)

(define-read-only (get-mint-record (tx-hash (buff 32)) (source-chain uint))
  (map-get? mint-records { tx-hash: tx-hash, source-chain: source-chain })
)

(define-public (transfer (amount uint) (sender principal) (recipient principal) (memo (optional (buff 34))))
  (begin
    (asserts! (or (is-eq tx-sender sender) (is-eq contract-caller sender)) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (is-valid-recipient recipient) ERR_INVALID_RECIPIENT)
    (try! (ft-transfer? wrapped-stx amount sender recipient))
    (match memo m (print m) 0x)
    (ok true)
  )
)

(define-private (transfer-single (transfer-data { recipient: principal, amount: uint }) (previous-result (response bool uint)))
  (begin
    (try! previous-result)
    (asserts! (> (get amount transfer-data) u0) ERR_INVALID_AMOUNT)
    (asserts! (is-valid-recipient (get recipient transfer-data)) ERR_INVALID_RECIPIENT)
    (ft-transfer? wrapped-stx (get amount transfer-data) tx-sender (get recipient transfer-data))
  )
)

(define-public (batch-transfer (transfers (list 200 { recipient: principal, amount: uint })))
  (begin
    (asserts! (> (len transfers) u0) ERR_INVALID_AMOUNT)
    (fold transfer-single transfers (ok true))
  )
)

(define-public (wrap-tokens (amount uint) (target-chain uint) (destination-address (buff 64)))
  (let
    (
      (current-nonce (var-get nonce-tracker))
      (request-id (sha256 (concat 
                     (concat (unwrap-panic (to-consensus-buff? tx-sender)) 
                             (unwrap-panic (to-consensus-buff? amount))) 
                     (unwrap-panic (to-consensus-buff? current-nonce)))))
    )
    (asserts! (var-get bridge-active) ERR_BRIDGE_PAUSED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (> target-chain u0) ERR_INVALID_AMOUNT)
    (asserts! (> (len destination-address) u0) ERR_INVALID_RECIPIENT)
    (asserts! (is-none (map-get? wrap-requests { request-hash: request-id, target-chain: target-chain })) ERR_TX_REPLAY)
    
    (try! (ft-burn? wrapped-stx amount tx-sender))
    
    (map-set wrap-requests
      { request-hash: request-id, target-chain: target-chain }
      {
        requester: tx-sender,
        destination-address: destination-address,
        amount: amount,
        timestamp: block-height,
        completed: true
      }
    )
    
    (var-set nonce-tracker (+ current-nonce u1))
    
    (print {
      event: "tokens-wrapped",
      request-id: request-id,
      requester: tx-sender,
      destination: destination-address,
      amount: amount,
      target-chain: target-chain
    })
    
    (ok request-id)
  )
)

(define-public (mint-wrapped (amount uint) (recipient principal) (source-chain uint) (tx-hash (buff 32)))
  (begin
    (asserts! (var-get bridge-active) ERR_BRIDGE_PAUSED)
    (asserts! (is-guardian tx-sender) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (is-valid-recipient recipient) ERR_INVALID_RECIPIENT)
    (asserts! (> source-chain u0) ERR_INVALID_AMOUNT)
    (asserts! (> (len tx-hash) u0) ERR_INVALID_AMOUNT)
    (asserts! (is-none (map-get? mint-records { tx-hash: tx-hash, source-chain: source-chain })) ERR_TX_REPLAY)
    
    (try! (ft-mint? wrapped-stx amount recipient))
    
    (map-set mint-records
      { tx-hash: tx-hash, source-chain: source-chain }
      {
        recipient: recipient,
        amount: amount,
        timestamp: block-height,
        processed: true
      }
    )
    
    (print {
      event: "tokens-minted",
      tx-hash: tx-hash,
      recipient: recipient,
      amount: amount,
      source-chain: source-chain
    })
    
    (ok true)
  )
)

(define-public (add-guardian (guardian principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-valid-recipient guardian) ERR_INVALID_RECIPIENT)
    (ok (map-set bridge-guardians guardian true))
  )
)

(define-public (remove-guardian (guardian principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-valid-recipient guardian) ERR_INVALID_RECIPIENT)
    (ok (map-set bridge-guardians guardian false))
  )
)

(define-public (toggle-bridge)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (ok (var-set bridge-active (not (var-get bridge-active))))
  )
)

(define-public (set-token-uri (new-uri (optional (string-utf8 256))))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (match new-uri
      uri (var-set token-uri (some uri))
      (var-set token-uri none)
    )
    (ok true)
  )
)

(begin
  (try! (ft-mint? wrapped-stx u10500000000000 CONTRACT_OWNER))
)