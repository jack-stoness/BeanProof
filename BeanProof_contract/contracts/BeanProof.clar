;; title: BeanProof
;; version: 1.0.0
;; summary: Tokenizes coffee bean batches with verifiable fair trade and origin guarantees
;; description: This contract enables the tokenization of coffee bean batches,
;; utilizing oracle data for verifiable fair trade certification and origin tracking on the Stacks blockchain.

;; traits
;;

;; token definitions
;; Non-fungible token representing individual coffee bean batches
(define-non-fungible-token bean-batch uint)

;; constants
;;
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-oracle (err u104))
(define-constant err-not-certified (err u105))

;; data vars
;;
(define-data-var last-batch-id uint u0)

;; data maps
;;
;; Map to store authorized oracles
(define-map authorized-oracles principal bool)

;; Map to store batch information
(define-map batches uint {
    origin: (string-ascii 100),
    farm-name: (string-ascii 100),
    harvest-date: uint,
    quantity-kg: uint,
    variety: (string-ascii 50),
    altitude-meters: uint,
    certified-fair-trade: bool,
    certified-organic: bool,
    oracle: principal,
    timestamp: uint
})

;; Map to track batch ownership
(define-map batch-owners uint principal)

;; Map to store batch verification hashes (for data integrity)
(define-map batch-verification-hash uint (buff 32))

;; Map to track transfer history
(define-map transfer-history {batch-id: uint, transfer-id: uint} {
    from: principal,
    to: principal,
    timestamp: uint
})

;; Map to count transfers per batch
(define-map batch-transfer-count uint uint)

;; public functions
;;

;; Initialize contract and set deployer as authorized oracle
(define-public (initialize)
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set authorized-oracles contract-owner true))
    )
)

;; Add an authorized oracle (only contract owner can do this)
(define-public (add-oracle (oracle principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set authorized-oracles oracle true))
    )
)

;; Remove an authorized oracle
(define-public (remove-oracle (oracle principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set authorized-oracles oracle false))
    )
)

;; Register a new coffee bean batch (only authorized oracles)
(define-public (register-batch
    (origin (string-ascii 100))
    (farm-name (string-ascii 100))
    (harvest-date uint)
    (quantity-kg uint)
    (variety (string-ascii 50))
    (altitude-meters uint)
    (certified-fair-trade bool)
    (certified-organic bool)
    (verification-hash (buff 32))
    (owner principal))
    (let
        (
            (batch-id (+ (var-get last-batch-id) u1))
        )
        (asserts! (is-oracle-authorized tx-sender) err-invalid-oracle)
        (try! (nft-mint? bean-batch batch-id owner))
        (map-set batches batch-id {
            origin: origin,
            farm-name: farm-name,
            harvest-date: harvest-date,
            quantity-kg: quantity-kg,
            variety: variety,
            altitude-meters: altitude-meters,
            certified-fair-trade: certified-fair-trade,
            certified-organic: certified-organic,
            oracle: tx-sender,
            timestamp: stacks-block-height
        })
        (map-set batch-owners batch-id owner)
        (map-set batch-verification-hash batch-id verification-hash)
        (map-set batch-transfer-count batch-id u0)
        (var-set last-batch-id batch-id)
        (ok batch-id)
    )
)

;; Transfer batch ownership
(define-public (transfer-batch (batch-id uint) (recipient principal))
    (let
        (
            (current-owner (unwrap! (nft-get-owner? bean-batch batch-id) err-not-found))
            (transfer-count (default-to u0 (map-get? batch-transfer-count batch-id)))
            (new-transfer-count (+ transfer-count u1))
        )
        (asserts! (is-eq tx-sender current-owner) err-unauthorized)
        (try! (nft-transfer? bean-batch batch-id tx-sender recipient))
        (map-set batch-owners batch-id recipient)
        (map-set transfer-history {batch-id: batch-id, transfer-id: new-transfer-count} {
            from: tx-sender,
            to: recipient,
            timestamp: stacks-block-height
        })
        (map-set batch-transfer-count batch-id new-transfer-count)
        (ok true)
    )
)

;; Update certification status (only authorized oracles)
(define-public (update-certification
    (batch-id uint)
    (certified-fair-trade bool)
    (certified-organic bool))
    (let
        (
            (batch-data (unwrap! (map-get? batches batch-id) err-not-found))
        )
        (asserts! (is-oracle-authorized tx-sender) err-invalid-oracle)
        (ok (map-set batches batch-id
            (merge batch-data {
                certified-fair-trade: certified-fair-trade,
                certified-organic: certified-organic
            })
        ))
    )
)

;; Verify batch data integrity using hash
(define-public (verify-batch-hash (batch-id uint) (provided-hash (buff 32)))
    (let
        (
            (stored-hash (unwrap! (map-get? batch-verification-hash batch-id) err-not-found))
        )
        (ok (is-eq stored-hash provided-hash))
    )
)

;; read only functions
;;

;; Check if a principal is an authorized oracle
(define-read-only (is-oracle-authorized (oracle principal))
    (default-to false (map-get? authorized-oracles oracle))
)

;; Get batch information
(define-read-only (get-batch-info (batch-id uint))
    (map-get? batches batch-id)
)

;; Get batch owner
(define-read-only (get-batch-owner (batch-id uint))
    (nft-get-owner? bean-batch batch-id)
)

;; Get batch verification hash
(define-read-only (get-batch-verification-hash (batch-id uint))
    (map-get? batch-verification-hash batch-id)
)

;; Get transfer history for a specific transfer
(define-read-only (get-transfer-info (batch-id uint) (transfer-id uint))
    (map-get? transfer-history {batch-id: batch-id, transfer-id: transfer-id})
)

;; Get total number of transfers for a batch
(define-read-only (get-transfer-count (batch-id uint))
    (default-to u0 (map-get? batch-transfer-count batch-id))
)

;; Check if a batch is certified fair trade
(define-read-only (is-fair-trade-certified (batch-id uint))
    (match (map-get? batches batch-id)
        batch-data (ok (get certified-fair-trade batch-data))
        err-not-found
    )
)

;; Check if a batch is certified organic
(define-read-only (is-organic-certified (batch-id uint))
    (match (map-get? batches batch-id)
        batch-data (ok (get certified-organic batch-data))
        err-not-found
    )
)

;; Get the last registered batch ID
(define-read-only (get-last-batch-id)
    (ok (var-get last-batch-id))
)

;; Get contract owner
(define-read-only (get-contract-owner)
    (ok contract-owner)
)

;; Get comprehensive batch details including ownership and verification
(define-read-only (get-full-batch-details (batch-id uint))
    (let
        (
            (batch-info (unwrap! (map-get? batches batch-id) err-not-found))
            (owner (unwrap! (nft-get-owner? bean-batch batch-id) err-not-found))
            (verification-hash (unwrap! (map-get? batch-verification-hash batch-id) err-not-found))
            (transfer-count (default-to u0 (map-get? batch-transfer-count batch-id)))
        )
        (ok {
            batch-info: batch-info,
            owner: owner,
            verification-hash: verification-hash,
            transfer-count: transfer-count
        })
    )
)

;; private functions
;;
