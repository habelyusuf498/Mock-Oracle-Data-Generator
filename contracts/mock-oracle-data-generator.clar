(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_ASSET (err u101))
(define-constant ERR_INVALID_PRICE (err u102))
(define-constant ERR_ASSET_NOT_FOUND (err u103))
(define-constant ERR_INVALID_TIMESTAMP (err u104))
(define-constant ERR_PRICE_TOO_OLD (err u105))
(define-constant ERR_SOURCE_NOT_FOUND (err u106))
(define-constant ERR_INVALID_WEIGHT (err u107))

(define-data-var contract-admin principal CONTRACT_OWNER)
(define-data-var price-staleness-threshold uint u3600)

(define-map asset-prices
  { asset-id: (string-ascii 10) }
  {
    price: uint,
    timestamp: uint,
    decimals: uint,
    active: bool
  }
)

(define-map price-history
  { asset-id: (string-ascii 10), height: uint }
  {
    price: uint,
    timestamp: uint
  }
)

(define-map authorized-updaters principal bool)

(define-map asset-configs
  { asset-id: (string-ascii 10) }
  {
    min-price: uint,
    max-price: uint,
    volatility-factor: uint
  }
)

(define-map price-sources
  { asset-id: (string-ascii 10), source-id: (string-ascii 20) }
  {
    price: uint,
    weight: uint,
    timestamp: uint,
    active: bool
  }
)

(define-map source-registry
  (string-ascii 20)
  {
    name: (string-ascii 50),
    active: bool,
    total-weight: uint
  }
)

(define-read-only (get-contract-admin)
  (var-get contract-admin)
)

(define-read-only (get-price-staleness-threshold)
  (var-get price-staleness-threshold)
)

(define-read-only (is-authorized-updater (updater principal))
  (default-to false (map-get? authorized-updaters updater))
)

(define-read-only (get-asset-price (asset-id (string-ascii 10)))
  (map-get? asset-prices { asset-id: asset-id })
)

(define-read-only (get-current-price (asset-id (string-ascii 10)))
  (match (map-get? asset-prices { asset-id: asset-id })
    price-data (ok (get price price-data))
    ERR_ASSET_NOT_FOUND
  )
)

(define-read-only (get-price-with-timestamp (asset-id (string-ascii 10)))
  (match (map-get? asset-prices { asset-id: asset-id })
    price-data 
    (ok {
      price: (get price price-data),
      timestamp: (get timestamp price-data),
      decimals: (get decimals price-data)
    })
    ERR_ASSET_NOT_FOUND
  )
)

(define-read-only (is-price-fresh (asset-id (string-ascii 10)))
  (match (map-get? asset-prices { asset-id: asset-id })
    price-data
    (let ((current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
          (price-time (get timestamp price-data)))
      (ok (< (- current-time price-time) (var-get price-staleness-threshold))))
    ERR_ASSET_NOT_FOUND
  )
)

(define-read-only (get-historical-price (asset-id (string-ascii 10)) (height uint))
  (map-get? price-history { asset-id: asset-id, height: height })
)

(define-read-only (get-asset-config (asset-id (string-ascii 10)))
  (map-get? asset-configs { asset-id: asset-id })
)

(define-read-only (validate-price-range (asset-id (string-ascii 10)) (price uint))
  (match (map-get? asset-configs { asset-id: asset-id })
    config
    (and 
      (>= price (get min-price config))
      (<= price (get max-price config)))
    true
  )
)

(define-read-only (get-source-price (asset-id (string-ascii 10)) (source-id (string-ascii 20)))
  (map-get? price-sources { asset-id: asset-id, source-id: source-id })
)

(define-read-only (get-source-info (source-id (string-ascii 20)))
  (map-get? source-registry source-id)
)

(define-read-only (calculate-weighted-price (asset-id (string-ascii 10)))
  (let ((source-a (map-get? price-sources { asset-id: asset-id, source-id: "source-a" }))
        (source-b (map-get? price-sources { asset-id: asset-id, source-id: "source-b" }))
        (source-c (map-get? price-sources { asset-id: asset-id, source-id: "source-c" })))
    (let ((total-weighted-price
           (+ 
             (match source-a 
               data-a (if (get active data-a) (* (get price data-a) (get weight data-a)) u0) 
               u0)
             (match source-b 
               data-b (if (get active data-b) (* (get price data-b) (get weight data-b)) u0) 
               u0)
             (match source-c 
               data-c (if (get active data-c) (* (get price data-c) (get weight data-c)) u0) 
               u0)))
          (total-weight 
           (+ 
             (match source-a 
               data-a (if (get active data-a) (get weight data-a) u0) 
               u0)
             (match source-b 
               data-b (if (get active data-b) (get weight data-b) u0) 
               u0)
             (match source-c 
               data-c (if (get active data-c) (get weight data-c) u0) 
               u0))))
               (if (> total-weight u0)
               (ok (/ total-weighted-price total-weight))
               ERR_ASSET_NOT_FOUND))))

(define-public (set-contract-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    (var-set contract-admin new-admin)
    (ok true)
  )
)

(define-public (set-price-staleness-threshold (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    (var-set price-staleness-threshold new-threshold)
    (ok true)
  )
)

(define-public (add-authorized-updater (updater principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    (map-set authorized-updaters updater true)
    (ok true)
  )
)

(define-public (remove-authorized-updater (updater principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    (map-delete authorized-updaters updater)
    (ok true)
  )
)

(define-public (add-asset (asset-id (string-ascii 10)) (initial-price uint) (decimals uint) (min-price uint) (max-price uint) (volatility-factor uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    (asserts! (> initial-price u0) ERR_INVALID_PRICE)
    (asserts! (< min-price max-price) ERR_INVALID_PRICE)
    (asserts! (and (>= initial-price min-price) (<= initial-price max-price)) ERR_INVALID_PRICE)
    
    (map-set asset-configs 
      { asset-id: asset-id }
      {
        min-price: min-price,
        max-price: max-price,
        volatility-factor: volatility-factor
      }
    )
    
    (map-set asset-prices
      { asset-id: asset-id }
      {
        price: initial-price,
        timestamp: (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))),
        decimals: decimals,
        active: true
      }
    )
    (ok true)
  )
)

(define-public (update-price (asset-id (string-ascii 10)) (new-price uint))
  (let ((current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1)))))
    (begin
      (asserts! 
        (or 
          (is-eq tx-sender (var-get contract-admin))
          (is-authorized-updater tx-sender)
        ) 
        ERR_UNAUTHORIZED
      )
      (asserts! (> new-price u0) ERR_INVALID_PRICE)
      (asserts! (validate-price-range asset-id new-price) ERR_INVALID_PRICE)
      
      (match (map-get? asset-prices { asset-id: asset-id })
        existing-data
        (begin
          (map-set price-history
            { asset-id: asset-id, height: stacks-block-height }
            {
              price: (get price existing-data),
              timestamp: (get timestamp existing-data)
            }
          )
          
          (map-set asset-prices
            { asset-id: asset-id }
            {
              price: new-price,
              timestamp: current-time,
              decimals: (get decimals existing-data),
              active: (get active existing-data)
            }
          )
          (ok true)
        )
        ERR_ASSET_NOT_FOUND
      )
    )
  )
)

(define-public (batch-update-prices (updates (list 10 { asset-id: (string-ascii 10), price: uint })))
  (begin
    (asserts! 
      (or 
        (is-eq tx-sender (var-get contract-admin))
        (is-authorized-updater tx-sender)
      ) 
      ERR_UNAUTHORIZED
    )
    (ok (map update-single-price updates))
  )
)

(define-private (update-single-price (update { asset-id: (string-ascii 10), price: uint }))
  (let ((asset-id (get asset-id update))
        (price (get price update)))
    (unwrap-panic (update-price asset-id price))
  )
)

(define-public (deactivate-asset (asset-id (string-ascii 10)))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    
    (match (map-get? asset-prices { asset-id: asset-id })
      existing-data
      (begin
        (map-set asset-prices
          { asset-id: asset-id }
          (merge existing-data { active: false })
        )
        (ok true)
      )
      ERR_ASSET_NOT_FOUND
    )
  )
)

(define-public (reactivate-asset (asset-id (string-ascii 10)))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    
    (match (map-get? asset-prices { asset-id: asset-id })
      existing-data
      (begin
        (map-set asset-prices
          { asset-id: asset-id }
          (merge existing-data { active: true })
        )
        (ok true)
      )
      ERR_ASSET_NOT_FOUND
    )
  )
)

(define-public (simulate-price-movement (asset-id (string-ascii 10)) (movement-percentage uint) (is-increase bool))
  (begin
    (asserts! 
      (or 
        (is-eq tx-sender (var-get contract-admin))
        (is-authorized-updater tx-sender)
      ) 
      ERR_UNAUTHORIZED
    )
    
    (match (map-get? asset-prices { asset-id: asset-id })
      price-data
      (let ((current-price (get price price-data))
            (movement-amount (/ (* current-price movement-percentage) u100))
            (new-price (if is-increase 
                         (+ current-price movement-amount)
                         (- current-price movement-amount))))
        (begin
          (asserts! (validate-price-range asset-id new-price) ERR_INVALID_PRICE)
          (update-price asset-id new-price)
        )
      )
      ERR_ASSET_NOT_FOUND
    )
  )
)

(define-public (emergency-stop-all-feeds)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    (ok true)
  )
)

(define-public (register-price-source (source-id (string-ascii 20)) (name (string-ascii 50)) (weight uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    (asserts! (> weight u0) ERR_INVALID_WEIGHT)
    (map-set source-registry source-id
      {
        name: name,
        active: true,
        total-weight: weight
      })
    (ok true)
  )
)

(define-public (update-source-price (asset-id (string-ascii 10)) (source-id (string-ascii 20)) (price uint))
  (let ((current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1)))))
    (begin
      (asserts! 
        (or 
          (is-eq tx-sender (var-get contract-admin))
          (is-authorized-updater tx-sender)
        ) 
        ERR_UNAUTHORIZED
      )
      (asserts! (> price u0) ERR_INVALID_PRICE)
      (asserts! (validate-price-range asset-id price) ERR_INVALID_PRICE)
      
      (match (map-get? source-registry source-id)
        source-info
        (begin
          (asserts! (get active source-info) ERR_SOURCE_NOT_FOUND)
          (map-set price-sources 
            { asset-id: asset-id, source-id: source-id }
            {
              price: price,
              weight: (get total-weight source-info),
              timestamp: current-time,
              active: true
            })
          
          (match (calculate-weighted-price asset-id)
            aggregated-price
            (begin
              (map-set asset-prices
                { asset-id: asset-id }
                (merge 
                  (default-to { price: u0, timestamp: u0, decimals: u6, active: false } 
                             (map-get? asset-prices { asset-id: asset-id }))
                  { price: aggregated-price, timestamp: current-time }))
              (ok true))
            err-val
            (ok true))
        )
        ERR_SOURCE_NOT_FOUND
      )
    )
  )
)

(define-public (toggle-source-status (source-id (string-ascii 20)) (active bool))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    (match (map-get? source-registry source-id)
      source-info
      (begin
        (map-set source-registry source-id
          (merge source-info { active: active }))
        (ok true))
      ERR_SOURCE_NOT_FOUND)
  )
)

;; Initialize contract owner as authorized updater
(map-set authorized-updaters CONTRACT_OWNER true)

(map-set asset-prices 
  { asset-id: "STX" }
  {
    price: u100000000,
    timestamp: u0,
    decimals: u6,
    active: true
  }
)

(map-set asset-configs
  { asset-id: "STX" }
  {
    min-price: u1000000,
    max-price: u1000000000,
    volatility-factor: u10
  }
)

(map-set asset-prices 
  { asset-id: "BTC" }
  {
    price: u4500000000000,
    timestamp: u0,
    decimals: u8,
    active: true
  }
)

(map-set asset-configs
  { asset-id: "BTC" }
  {
    min-price: u1000000000000,
    max-price: u10000000000000,
    volatility-factor: u5
  }
)

(map-set source-registry "source-a"
  {
    name: "Primary Exchange Feed",
    active: true,
    total-weight: u50
  }
)

(map-set source-registry "source-b"
  {
    name: "Secondary Exchange Feed",
    active: true,
    total-weight: u30
  }
)

(map-set source-registry "source-c"
  {
    name: "Backup API Feed",
    active: true,
    total-weight: u20
  }
)
