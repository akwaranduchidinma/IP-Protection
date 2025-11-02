;; Blockchain IP Registry - Decentralized proof of creation system Contract
;; Enables creators to establish immutable, timestamped ownership records of intellectual
;; property through cryptographic hashing. Provides registration, transfer, verification,
;; and metadata management capabilities for digital assets on the blockchain.

;; Error codes for access control and validation failures
(define-constant ERR-UNAUTHORIZED-ACCESS (err u1000))
(define-constant ERR-INVALID-HASH-LENGTH (err u1001))
(define-constant ERR-EMPTY-HASH-VALUE (err u1002))
(define-constant ERR-DUPLICATE-HASH-ENTRY (err u1003))
(define-constant ERR-RECORD-NOT-FOUND (err u1004))
(define-constant ERR-INVALID-ASSET-ID (err u1005))
(define-constant ERR-ASSET-ID-OUT-OF-RANGE (err u1006))
(define-constant ERR-NOT-ADMIN (err u1007))
(define-constant ERR-REVOKED-REGISTRATION (err u1008))
(define-constant ERR-ARRAY-SIZE-MISMATCH (err u1009))
(define-constant ERR-BATCH-SIZE-EXCEEDED (err u1010))
(define-constant ERR-REGISTRATION-FAILED (err u1011))
(define-constant ERR-INVALID-ADDRESS (err u1012))
(define-constant ERR-INVALID-FEE-AMOUNT (err u1013))
(define-constant ERR-EMPTY-METADATA (err u1014))
(define-constant ERR-FEE-LIMIT-EXCEEDED (err u1015))
(define-constant ERR-LICENSE-NOT-FOUND (err u1016))
(define-constant ERR-LICENSE-EXPIRED (err u1017))
(define-constant ERR-LICENSE-ALREADY-EXISTS (err u1018))

;; Maximum allowable registration fee in microSTX
(define-constant max-fee-limit u1000000000)

;; Contract administrator with elevated privileges
(define-data-var contract-admin principal tx-sender)

;; Sequential counter for unique asset identification
(define-data-var next-asset-id uint u0)

;; Registration cost in microSTX per IP asset
(define-data-var registration-fee uint u1000000)

;; Core storage mapping for IP asset records
(define-map ip-assets
  { asset-id: uint }
  { 
    creator: principal,
    owner: principal, 
    registered-at: uint,
    content-hash: (buff 32),
    metadata-uri: (string-utf8 256),
    is-active: bool
  }
)

;; Reverse lookup index from content hash to asset ID
(define-map hash-registry
  { content-hash: (buff 32) }
  { asset-id: uint }
)

;; License storage for IP usage rights and permissions
(define-map ip-licenses
  { asset-id: uint, licensee: principal }
  {
    license-type: (string-utf8 64),
    granted-at: uint,
    expires-at: (optional uint),
    terms: (string-utf8 256),
    is-revoked: bool
  }
)

;; Counter for tracking total licenses issued
(define-data-var total-licenses-issued uint u0)

;; Broadcasts IP registration event to blockchain
(define-public (log-registration (asset-id uint) (owner principal) (hash (buff 32)))
  (ok (print { 
    event: "ip-registered", 
    asset-id: asset-id, 
    owner: owner, 
    content-hash: hash 
  }))
)

;; Broadcasts ownership transfer event to blockchain
(define-public (log-transfer (asset-id uint) (from principal) (to principal))
  (ok (print { 
    event: "ownership-transferred", 
    asset-id: asset-id, 
    previous-owner: from, 
    new-owner: to 
  }))
)

;; Broadcasts metadata update event to blockchain
(define-public (log-metadata-update (asset-id uint) (updater principal))
  (ok (print { 
    event: "metadata-updated", 
    asset-id: asset-id, 
    updated-by: updater 
  }))
)

;; Broadcasts status change event to blockchain
(define-public (log-status-change (asset-id uint) (active bool))
  (ok (print { 
    event: "status-changed", 
    asset-id: asset-id, 
    is-active: active 
  }))
)

;; Broadcasts license grant event to blockchain
(define-public (log-license-grant (asset-id uint) (licensee principal) (license-type (string-utf8 64)))
  (ok (print {
    event: "license-granted",
    asset-id: asset-id,
    licensee: licensee,
    license-type: license-type
  }))
)

;; Broadcasts license revocation event to blockchain
(define-public (log-license-revoke (asset-id uint) (licensee principal))
  (ok (print {
    event: "license-revoked",
    asset-id: asset-id,
    licensee: licensee
  }))
)

;; Verifies if caller is the contract administrator
(define-private (is-admin)
  (is-eq tx-sender (var-get contract-admin))
)

;; Validates that principal is not the zero address
(define-private (is-valid-principal (addr principal))
  (not (is-eq addr 'SP000000000000000000002Q6VF78)))

;; Ensures metadata string contains data
(define-private (has-metadata (meta (string-utf8 256)))
  (> (len meta) u0))

;; Confirms asset ID exists in registry
(define-private (is-valid-asset-id (id uint))
  (and 
    (> id u0)
    (<= id (var-get next-asset-id))
  )
)

;; Checks if license is currently valid and not expired
(define-private (is-license-valid (license-data {license-type: (string-utf8 64), granted-at: uint, expires-at: (optional uint), terms: (string-utf8 256), is-revoked: bool}))
  (and
    (not (get is-revoked license-data))
    (match (get expires-at license-data)
      expiry (>= expiry block-height)
      true
    )
  )
)

;; Validates license type string is not empty
(define-private (is-valid-license-type (license-type (string-utf8 64)))
  (> (len license-type) u0)
)

;; Validates expiration date is in the future if provided
(define-private (is-valid-expiration (expiration (optional uint)))
  (match expiration
    exp-date (> exp-date block-height)
    true
  )
)

;; Transfers contract administration to new principal
(define-public (transfer-admin-rights (new-admin principal))
  (begin
    (asserts! (is-admin) ERR-NOT-ADMIN)
    (asserts! (is-valid-principal new-admin) ERR-INVALID-ADDRESS)
    (var-set contract-admin new-admin)
    (ok true)
  )
)

;; Updates registration fee for new IP assets
(define-public (set-registration-fee (new-fee uint))
  (begin
    (asserts! (is-admin) ERR-NOT-ADMIN)
    (asserts! (<= new-fee max-fee-limit) ERR-FEE-LIMIT-EXCEEDED)
    (var-set registration-fee new-fee)
    (ok true)
  )
)

;; Registers new IP asset with cryptographic proof of creation
(define-public (register-ip-asset (hash (buff 32)) (metadata (string-utf8 256)))
  (let
    (
      (asset-id (+ (var-get next-asset-id) u1))
      (fee-amount (var-get registration-fee))
    )
    (asserts! (is-eq (len hash) u32) ERR-INVALID-HASH-LENGTH)
    (asserts! (not (is-eq hash 0x0000000000000000000000000000000000000000000000000000000000000000)) ERR-EMPTY-HASH-VALUE)
    (asserts! (is-none (map-get? hash-registry { content-hash: hash })) ERR-DUPLICATE-HASH-ENTRY)
    (asserts! (has-metadata metadata) ERR-EMPTY-METADATA)
    
    (if (> fee-amount u0)
      (unwrap! (stx-transfer? fee-amount tx-sender (as-contract tx-sender)) ERR-UNAUTHORIZED-ACCESS)
      true
    )
    
    (map-set ip-assets
      { asset-id: asset-id }
      { 
        creator: tx-sender, 
        owner: tx-sender,
        registered-at: block-height, 
        content-hash: hash,
        metadata-uri: metadata,
        is-active: true
      }
    )
    
    (map-set hash-registry
      { content-hash: hash }
      { asset-id: asset-id }
    )
    
    (var-set next-asset-id asset-id)
    
    (unwrap! (log-registration asset-id tx-sender hash) ERR-UNAUTHORIZED-ACCESS)
    
    (ok asset-id)
  )
)

;; Transfers IP asset ownership to specified recipient
(define-public (transfer-ownership (asset-id uint) (recipient principal))
  (begin
    (asserts! (is-valid-asset-id asset-id) ERR-INVALID-ASSET-ID)
    (asserts! (is-valid-principal recipient) ERR-INVALID-ADDRESS)
    
    (let
      (
        (asset-data (map-get? ip-assets { asset-id: asset-id }))
      )
      (asserts! (is-some asset-data) ERR-RECORD-NOT-FOUND)
      (let
        (
          (record (unwrap-panic asset-data))
        )
        (asserts! (is-eq tx-sender (get owner record)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (get is-active record) ERR-REVOKED-REGISTRATION)
        
        (map-set ip-assets
          { asset-id: asset-id }
          (merge record { owner: recipient })
        )
        
        (unwrap! (log-transfer asset-id tx-sender recipient) ERR-UNAUTHORIZED-ACCESS)
        
        (ok true)
      )
    )
  )
)

;; Updates metadata URI for existing IP asset
(define-public (update-metadata (asset-id uint) (new-metadata (string-utf8 256)))
  (begin
    (asserts! (is-valid-asset-id asset-id) ERR-INVALID-ASSET-ID)
    (asserts! (has-metadata new-metadata) ERR-EMPTY-METADATA)
    
    (let
      (
        (asset-data (map-get? ip-assets { asset-id: asset-id }))
      )
      (asserts! (is-some asset-data) ERR-RECORD-NOT-FOUND)
      (let
        (
          (record (unwrap-panic asset-data))
        )
        (asserts! (is-eq tx-sender (get owner record)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (get is-active record) ERR-REVOKED-REGISTRATION)
        
        (map-set ip-assets
          { asset-id: asset-id }
          (merge record { metadata-uri: new-metadata })
        )
        
        (unwrap! (log-metadata-update asset-id tx-sender) ERR-UNAUTHORIZED-ACCESS)
        
        (ok true)
      )
    )
  )
)

;; Activates or deactivates IP asset registration
(define-public (set-active-status (asset-id uint) (active bool))
  (begin
    (asserts! (is-valid-asset-id asset-id) ERR-INVALID-ASSET-ID)
    
    (let
      (
        (asset-data (map-get? ip-assets { asset-id: asset-id }))
      )
      (asserts! (is-some asset-data) ERR-RECORD-NOT-FOUND)
      (let
        (
          (record (unwrap-panic asset-data))
        )
        (asserts! (or 
                    (is-eq tx-sender (get owner record))
                    (is-admin)
                  ) 
                  ERR-UNAUTHORIZED-ACCESS)
        
        (map-set ip-assets
          { asset-id: asset-id }
          (merge record { is-active: active })
        )
        
        (unwrap! (log-status-change asset-id active) ERR-UNAUTHORIZED-ACCESS)
        
        (ok true)
      )
    )
  )
)

;; Grants usage license for IP asset to specified principal
(define-public (grant-license 
                (asset-id uint) 
                (licensee principal) 
                (license-type (string-utf8 64))
                (expiration (optional uint))
                (terms (string-utf8 256)))
  (begin
    (asserts! (is-valid-asset-id asset-id) ERR-INVALID-ASSET-ID)
    (asserts! (is-valid-principal licensee) ERR-INVALID-ADDRESS)
    (asserts! (is-valid-license-type license-type) ERR-EMPTY-METADATA)
    (asserts! (is-valid-expiration expiration) ERR-INVALID-ASSET-ID)
    (asserts! (has-metadata terms) ERR-EMPTY-METADATA)
    
    (let
      (
        (asset-data (map-get? ip-assets { asset-id: asset-id }))
        (existing-license (map-get? ip-licenses { asset-id: asset-id, licensee: licensee }))
      )
      (asserts! (is-some asset-data) ERR-RECORD-NOT-FOUND)
      
      (let
        (
          (record (unwrap-panic asset-data))
        )
        (asserts! (is-eq tx-sender (get owner record)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (get is-active record) ERR-REVOKED-REGISTRATION)
        
        (if (is-some existing-license)
          (let ((license (unwrap-panic existing-license)))
            (asserts! (not (is-license-valid license)) ERR-LICENSE-ALREADY-EXISTS)
            true
          )
          true
        )
        
        (map-set ip-licenses
          { asset-id: asset-id, licensee: licensee }
          {
            license-type: license-type,
            granted-at: block-height,
            expires-at: expiration,
            terms: terms,
            is-revoked: false
          }
        )
        
        (var-set total-licenses-issued (+ (var-get total-licenses-issued) u1))
        
        (unwrap! (log-license-grant asset-id licensee license-type) ERR-UNAUTHORIZED-ACCESS)
        
        (ok true)
      )
    )
  )
)

;; Revokes existing license for IP asset
(define-public (revoke-license (asset-id uint) (licensee principal))
  (begin
    (asserts! (is-valid-asset-id asset-id) ERR-INVALID-ASSET-ID)
    (asserts! (is-valid-principal licensee) ERR-INVALID-ADDRESS)
    
    (let
      (
        (asset-data (map-get? ip-assets { asset-id: asset-id }))
        (license-data (map-get? ip-licenses { asset-id: asset-id, licensee: licensee }))
      )
      (asserts! (is-some asset-data) ERR-RECORD-NOT-FOUND)
      (asserts! (is-some license-data) ERR-LICENSE-NOT-FOUND)
      
      (let
        (
          (record (unwrap-panic asset-data))
          (license (unwrap-panic license-data))
        )
        (asserts! (or 
                    (is-eq tx-sender (get owner record))
                    (is-admin)
                  ) 
                  ERR-UNAUTHORIZED-ACCESS)
        
        (map-set ip-licenses
          { asset-id: asset-id, licensee: licensee }
          (merge license { is-revoked: true })
        )
        
        (unwrap! (log-license-revoke asset-id licensee) ERR-UNAUTHORIZED-ACCESS)
        
        (ok true)
      )
    )
  )
)

;; Registers multiple IP assets in single transaction for efficiency
(define-public (register-batch
                (hash-1 (buff 32)) (metadata-1 (string-utf8 256))
                (hash-2 (optional (buff 32))) (metadata-2 (optional (string-utf8 256)))
                (hash-3 (optional (buff 32))) (metadata-3 (optional (string-utf8 256))))
  (let
    (
      (id-1 (try! (register-ip-asset hash-1 metadata-1)))
      (result-ids (list id-1))
    )
    (if (and (is-some hash-2) (is-some metadata-2))
      (let
        (
          (id-2 (try! (register-ip-asset (unwrap! hash-2 (err u0)) (unwrap! metadata-2 (err u0)))))
          (updated-results (append result-ids id-2))
        )
        (if (and (is-some hash-3) (is-some metadata-3))
          (let
            (
              (id-3 (try! (register-ip-asset (unwrap! hash-3 (err u0)) (unwrap! metadata-3 (err u0)))))
              (final-results (append updated-results id-3))
            )
            (ok final-results)
          )
          (ok updated-results)
        )
      )
      (ok result-ids)
    )
  )
)

;; Returns current registration fee in microSTX
(define-read-only (get-registration-fee)
  (var-get registration-fee)
)

;; Returns current contract administrator address
(define-read-only (get-admin)
  (var-get contract-admin)
)

;; Retrieves current owner of specified IP asset
(define-read-only (get-owner (asset-id uint))
  (let
    (
      (asset-data (map-get? ip-assets { asset-id: asset-id }))
    )
    (if (is-some asset-data)
      (ok (get owner (unwrap-panic asset-data)))
      ERR-RECORD-NOT-FOUND
    )
  )
)

;; Retrieves original creator of IP asset
(define-read-only (get-creator (asset-id uint))
  (let
    (
      (asset-data (map-get? ip-assets { asset-id: asset-id }))
    )
    (if (is-some asset-data)
      (ok (get creator (unwrap-panic asset-data)))
      ERR-RECORD-NOT-FOUND
    )
  )
)

;; Returns complete record for specified IP asset
(define-read-only (get-asset-details (asset-id uint))
  (let
    (
      (asset-data (map-get? ip-assets { asset-id: asset-id }))
    )
    (if (is-some asset-data)
      (ok (unwrap-panic asset-data))
      ERR-RECORD-NOT-FOUND
    )
  )
)

;; Verifies if provided hash matches registered content hash
(define-read-only (verify-hash (asset-id uint) (hash (buff 32)))
  (let
    (
      (asset-data (map-get? ip-assets { asset-id: asset-id }))
    )
    (if (is-some asset-data)
      (ok (is-eq (get content-hash (unwrap-panic asset-data)) hash))
      ERR-RECORD-NOT-FOUND
    )
  )
)

;; Checks if content hash already exists in registry
(define-read-only (is-hash-registered (hash (buff 32)))
  (is-some (map-get? hash-registry { content-hash: hash }))
)

;; Retrieves asset ID associated with content hash
(define-read-only (get-asset-by-hash (hash (buff 32)))
  (let
    (
      (hash-entry (map-get? hash-registry { content-hash: hash }))
    )
    (if (is-some hash-entry)
      (ok (get asset-id (unwrap-panic hash-entry)))
      ERR-RECORD-NOT-FOUND
    )
  )
)

;; Checks if IP asset registration is currently active
(define-read-only (is-active (asset-id uint))
  (let
    (
      (asset-data (map-get? ip-assets { asset-id: asset-id }))
    )
    (if (is-some asset-data)
      (ok (get is-active (unwrap-panic asset-data)))
      ERR-RECORD-NOT-FOUND
    )
  )
)

;; Returns total number of registered IP assets
(define-read-only (get-total-assets)
  (var-get next-asset-id)
)

;; Retrieves license details for specific asset and licensee
(define-read-only (get-license-details (asset-id uint) (licensee principal))
  (let
    (
      (license-data (map-get? ip-licenses { asset-id: asset-id, licensee: licensee }))
    )
    (if (is-some license-data)
      (ok (unwrap-panic license-data))
      ERR-LICENSE-NOT-FOUND
    )
  )
)

;; Checks if principal has valid active license for asset
(define-read-only (has-valid-license (asset-id uint) (licensee principal))
  (let
    (
      (license-data (map-get? ip-licenses { asset-id: asset-id, licensee: licensee }))
    )
    (if (is-some license-data)
      (ok (is-license-valid (unwrap-panic license-data)))
      (ok false)
    )
  )
)

;; Returns total number of licenses issued across all assets
(define-read-only (get-total-licenses)
  (var-get total-licenses-issued)
)