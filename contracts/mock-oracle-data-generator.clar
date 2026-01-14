(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_ASSET (err u101))
(define-constant ERR_INVALID_PRICE (err u102))
(define-constant ERR_ASSET_NOT_FOUND (err u103))
(define-constant ERR_INVALID_TIMESTAMP (err u104))
(define-constant ERR_PRICE_TOO_OLD (err u105))
(define-constant ERR_SOURCE_NOT_FOUND (err u106))
(define-constant ERR_INVALID_WEIGHT (err u107))
(define-constant ERR_CIRCUIT_BREAKER_ACTIVE (err u108))
(define-constant ERR_INVALID_THRESHOLD (err u109))
(define-constant ERR_PRICE_DEVIATION_EXCEEDED (err u110))
(define-constant ERR_INSUFFICIENT_OBSERVATIONS (err u111))
(define-constant ERR_INVALID_WINDOW (err u112))
(define-constant ERR_INSUFFICIENT_HISTORY (err u113))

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

(define-map circuit-breakers
  { asset-id: (string-ascii 10) }
  {
    max-deviation-percent: uint,
    cooldown-period: uint,
    triggered-at: uint,
    active: bool,
    trigger-count: uint
  }
)

(define-map circuit-breaker-events
  { asset-id: (string-ascii 10), event-id: uint }
  {
    old-price: uint,
    new-price: uint,
    deviation-percent: uint,
    triggered-at: uint,
    resolved-at: uint
  }
)

(define-map price-observations
  { asset-id: (string-ascii 10), observation-index: uint }
  {
    price: uint,
    timestamp: uint,
    cumulative-price: uint
  }
)

(define-map twap-configs
  { asset-id: (string-ascii 10) }
  {
    observation-count: uint,
    current-index: uint,
    initialized: bool
  }
)

(define-map twap-windows
  (string-ascii 10)
  uint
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

(define-read-only (get-circuit-breaker (asset-id (string-ascii 10)))
  (map-get? circuit-breakers { asset-id: asset-id })
)

(define-read-only (is-circuit-breaker-active (asset-id (string-ascii 10)))
  (match (map-get? circuit-breakers { asset-id: asset-id })
    breaker-info
    (and 
      (get active breaker-info)
      (let ((current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
            (triggered-time (get triggered-at breaker-info))
            (cooldown (get cooldown-period breaker-info)))
        (< current-time (+ triggered-time cooldown))))
    false)
)

(define-read-only (calculate-price-deviation (old-price uint) (new-price uint))
  (if (is-eq old-price u0)
    u0
    (let ((diff (if (> new-price old-price) 
                   (- new-price old-price) 
                   (- old-price new-price)))
          (percentage (/ (* diff u100) old-price)))
      percentage))
)

(define-read-only (get-circuit-breaker-event (asset-id (string-ascii 10)) (event-id uint))
  (map-get? circuit-breaker-events { asset-id: asset-id, event-id: event-id })
)

(define-read-only (get-twap-config (asset-id (string-ascii 10)))
  (map-get? twap-configs { asset-id: asset-id })
)

(define-read-only (get-observation (asset-id (string-ascii 10)) (index uint))
  (map-get? price-observations { asset-id: asset-id, observation-index: index })
)

(define-read-only (get-twap-window (window-name (string-ascii 10)))
  (map-get? twap-windows window-name)
)

(define-read-only (calculate-twap (asset-id (string-ascii 10)) (window-seconds uint))
  (let ((current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1)))))
    (match (map-get? twap-configs { asset-id: asset-id })
      config
      (let ((observation-count (get observation-count config))
            (current-index (get current-index config)))
        (if (< observation-count u2)
          ERR_INSUFFICIENT_OBSERVATIONS
          (let ((target-time (- current-time window-seconds)))
            (match (find-observation-before asset-id target-time current-index observation-count)
              old-obs
              (match (map-get? price-observations { asset-id: asset-id, observation-index: current-index })
                new-obs
                (let ((time-elapsed (- (get timestamp new-obs) (get timestamp old-obs)))
                      (cumulative-diff (- (get cumulative-price new-obs) (get cumulative-price old-obs))))
                  (if (> time-elapsed u0)
                    (ok (/ cumulative-diff time-elapsed))
                    ERR_INSUFFICIENT_OBSERVATIONS))
                ERR_INSUFFICIENT_OBSERVATIONS)
              ERR_INSUFFICIENT_OBSERVATIONS))))
      ERR_ASSET_NOT_FOUND))
)

(define-read-only (get-multiple-twaps (asset-id (string-ascii 10)))
  (ok {
    twap-1h: (ok-unwrap (calculate-twap asset-id u3600)),
    twap-4h: (ok-unwrap (calculate-twap asset-id u14400)),
    twap-24h: (ok-unwrap (calculate-twap asset-id u86400))
  })
)

(define-read-only (get-asset-snapshot (asset-id (string-ascii 10)))
  (match (map-get? asset-prices { asset-id: asset-id })
    price-data
    (let ((current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
          (price-time (get timestamp price-data))
          (fresh (< (- current-time price-time) (var-get price-staleness-threshold)))
          (weighted (ok-unwrap (calculate-weighted-price asset-id)))
          (cb-active (is-circuit-breaker-active asset-id))
          (twap1 (ok-unwrap (calculate-twap asset-id u3600)))
          (twap4 (ok-unwrap (calculate-twap asset-id u14400)))
          (twap24 (ok-unwrap (calculate-twap asset-id u86400))))
      (ok {
        price: (get price price-data),
        decimals: (get decimals price-data),
        active: (get active price-data),
        timestamp: price-time,
        fresh: fresh,
        weighted-price: weighted,
        circuit-active: cb-active,
        twap-1h: twap1,
        twap-4h: twap4,
        twap-24h: twap24,
        staleness-threshold: (var-get price-staleness-threshold)
      }))
    ERR_ASSET_NOT_FOUND)
)

(define-private (ok-unwrap (result (response uint uint)))
  (match result
    success success
    error u0)
)

(define-private (find-observation-before (asset-id (string-ascii 10)) (target-time uint) (current-index uint) (max-count uint))
  (if (< current-index u1)
    none
    (let ((prev-index (- current-index u1)))
      (match (map-get? price-observations { asset-id: asset-id, observation-index: prev-index })
        obs
        (if (<= (get timestamp obs) target-time)
          (some obs)
          none)
        none)))
)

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
      (asserts! (not (is-circuit-breaker-active asset-id)) ERR_CIRCUIT_BREAKER_ACTIVE)
      (try! (validate-price-change asset-id new-price))
      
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
          (unwrap-panic (update-twap-on-price-change asset-id new-price))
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
      (asserts! (not (is-circuit-breaker-active asset-id)) ERR_CIRCUIT_BREAKER_ACTIVE)
      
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

(define-public (configure-circuit-breaker (asset-id (string-ascii 10)) (max-deviation-percent uint) (cooldown-period uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    (asserts! (> max-deviation-percent u0) ERR_INVALID_THRESHOLD)
    (asserts! (>= max-deviation-percent u1) ERR_INVALID_THRESHOLD)
    (asserts! (<= max-deviation-percent u100) ERR_INVALID_THRESHOLD)
    (asserts! (> cooldown-period u0) ERR_INVALID_THRESHOLD)
    
    (map-set circuit-breakers
      { asset-id: asset-id }
      {
        max-deviation-percent: max-deviation-percent,
        cooldown-period: cooldown-period,
        triggered-at: u0,
        active: false,
        trigger-count: u0
      })
    (ok true)
  )
)

(define-public (trigger-circuit-breaker (asset-id (string-ascii 10)) (old-price uint) (new-price uint) (event-id uint))
  (let ((current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
        (deviation (calculate-price-deviation old-price new-price)))
    (begin
      (asserts! 
        (or 
          (is-eq tx-sender (var-get contract-admin))
          (is-authorized-updater tx-sender)
        ) 
        ERR_UNAUTHORIZED
      )
      
      (match (map-get? circuit-breakers { asset-id: asset-id })
        breaker-info
        (begin
          (map-set circuit-breakers
            { asset-id: asset-id }
            (merge breaker-info 
              { 
                active: true, 
                triggered-at: current-time,
                trigger-count: (+ (get trigger-count breaker-info) u1)
              }))
          
          (map-set circuit-breaker-events
            { asset-id: asset-id, event-id: event-id }
            {
              old-price: old-price,
              new-price: new-price,
              deviation-percent: deviation,
              triggered-at: current-time,
              resolved-at: u0
            })
          (ok true))
        ERR_ASSET_NOT_FOUND)
    ))
)

(define-public (resolve-circuit-breaker (asset-id (string-ascii 10)) (event-id uint))
  (let ((current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1)))))
    (begin
      (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
      
      (match (map-get? circuit-breakers { asset-id: asset-id })
        breaker-info
        (begin
          (map-set circuit-breakers
            { asset-id: asset-id }
            (merge breaker-info { active: false }))
          
          (match (map-get? circuit-breaker-events { asset-id: asset-id, event-id: event-id })
            event-info
            (begin
              (map-set circuit-breaker-events
                { asset-id: asset-id, event-id: event-id }
                (merge event-info { resolved-at: current-time }))
              (ok true))
            (ok true)))
        ERR_ASSET_NOT_FOUND)
    ))
)

(define-private (validate-price-change (asset-id (string-ascii 10)) (new-price uint))
  (match (map-get? asset-prices { asset-id: asset-id })
    current-data
    (let ((old-price (get price current-data)))
      (match (map-get? circuit-breakers { asset-id: asset-id })
        breaker-config
        (let ((deviation (calculate-price-deviation old-price new-price))
              (max-allowed (get max-deviation-percent breaker-config)))
          (if (and (> deviation max-allowed) (not (is-circuit-breaker-active asset-id)))
            (begin
              (unwrap-panic (trigger-circuit-breaker asset-id old-price new-price (get trigger-count breaker-config)))
              ERR_PRICE_DEVIATION_EXCEEDED)
            (ok true)))
        (ok true)))
    (ok true))
)

(define-public (initialize-twap (asset-id (string-ascii 10)) (max-observations uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    (asserts! (> max-observations u1) ERR_INVALID_WINDOW)
    (map-set twap-configs
      { asset-id: asset-id }
      {
        observation-count: u0,
        current-index: u0,
        initialized: true
      })
    (ok true)
  )
)

(define-public (record-observation (asset-id (string-ascii 10)) (price uint))
  (let ((current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1)))))
    (begin
      (asserts! 
        (or 
          (is-eq tx-sender (var-get contract-admin))
          (is-authorized-updater tx-sender)
        ) 
        ERR_UNAUTHORIZED
      )
      (match (map-get? twap-configs { asset-id: asset-id })
        config
        (let ((current-index (get current-index config))
              (observation-count (get observation-count config))
              (prev-cumulative (if (> observation-count u0)
                                 (get cumulative-price (default-to { price: u0, timestamp: u0, cumulative-price: u0 }
                                   (map-get? price-observations { asset-id: asset-id, observation-index: current-index })))
                                 u0))
              (new-cumulative (+ prev-cumulative price))
              (new-index (+ current-index u1)))
          (begin
            (map-set price-observations
              { asset-id: asset-id, observation-index: new-index }
              {
                price: price,
                timestamp: current-time,
                cumulative-price: new-cumulative
              })
            (map-set twap-configs
              { asset-id: asset-id }
              {
                observation-count: (+ observation-count u1),
                current-index: new-index,
                initialized: true
              })
            (ok true)))
        ERR_ASSET_NOT_FOUND)
    ))
)

(define-public (configure-twap-window (window-name (string-ascii 10)) (window-seconds uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    (asserts! (> window-seconds u0) ERR_INVALID_WINDOW)
    (map-set twap-windows window-name window-seconds)
    (ok true)
  )
)

(define-private (update-twap-on-price-change (asset-id (string-ascii 10)) (new-price uint))
  (match (map-get? twap-configs { asset-id: asset-id })
    config
    (if (get initialized config)
      (begin
        (unwrap-panic (record-observation asset-id new-price))
        (ok true))
      (ok true))
    (ok true))
)

(define-read-only (get-price-velocity (asset-id (string-ascii 10)))
  (match (map-get? twap-configs { asset-id: asset-id })
    config
    (let ((current-index (get current-index config)))
      (if (< current-index u1)
        ERR_INSUFFICIENT_HISTORY
        (let ((curr-obs (unwrap! (map-get? price-observations { asset-id: asset-id, observation-index: current-index }) ERR_INSUFFICIENT_HISTORY))
              (prev-obs (unwrap! (map-get? price-observations { asset-id: asset-id, observation-index: (- current-index u1) }) ERR_INSUFFICIENT_HISTORY)))
          (let ((curr-price (get price curr-obs))
                (prev-price (get price prev-obs))
                (time-diff (- (get timestamp curr-obs) (get timestamp prev-obs))))
            (if (is-eq time-diff u0)
              (ok { velocity: u0, direction: "FLAT" })
              (if (> curr-price prev-price)
                (ok { 
                  velocity: (/ (* (- curr-price prev-price) u10000) time-diff), 
                  direction: "UP" 
                })
                (if (< curr-price prev-price)
                  (ok { 
                    velocity: (/ (* (- prev-price curr-price) u10000) time-diff), 
                    direction: "DOWN" 
                  })
                  (ok { velocity: u0, direction: "FLAT" })
                )
              )
            )
          )
        )
      )
    )
    ERR_ASSET_NOT_FOUND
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

(map-set circuit-breakers
  { asset-id: "STX" }
  {
    max-deviation-percent: u15,
    cooldown-period: u1800,
    triggered-at: u0,
    active: false,
    trigger-count: u0
  }
)

(map-set circuit-breakers
  { asset-id: "BTC" }
  {
    max-deviation-percent: u10,
    cooldown-period: u3600,
    triggered-at: u0,
    active: false,
    trigger-count: u0
  }
)

(map-set twap-configs
  { asset-id: "STX" }
  {
    observation-count: u0,
    current-index: u0,
    initialized: true
  }
)

(map-set twap-configs
  { asset-id: "BTC" }
  {
    observation-count: u0,
    current-index: u0,
    initialized: true
  }
)

(map-set twap-windows "1h" u3600)
(map-set twap-windows "4h" u14400)
(map-set twap-windows "24h" u86400)
(map-set twap-windows "7d" u604800)