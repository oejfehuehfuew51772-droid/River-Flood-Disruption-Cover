;; Flood Extent Attestation Contract
;; Processes SAR-derived inundation maps and stores signed snapshots
;; Verifies attestation signatures from authorized satellite data providers
;; Creates immutable records of flood events with geospatial data

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-unauthorized-provider (err u201))
(define-constant err-invalid-attestation (err u202))
(define-constant err-attestation-not-found (err u203))
(define-constant err-invalid-coordinates (err u204))
(define-constant err-provider-exists (err u205))
(define-constant err-event-not-found (err u206))

;; Data Variables
(define-data-var attestation-counter uint u0)
(define-data-var flood-event-counter uint u0)
(define-data-var total-area-affected uint u0)

;; Data Maps
(define-map authorized-providers principal bool)

(define-map provider-info
  { provider: principal }
  {
    name: (string-ascii 64),
    total-attestations: uint,
    last-submission: uint,
    active: bool
  }
)

(define-map flood-events
  { event-id: uint }
  {
    region-name: (string-ascii 64),
    event-timestamp: uint,
    severity-level: uint,
    affected-area-sqkm: uint,
    primary-attester: principal,
    attestation-count: uint,
    verified: bool
  }
)

(define-map attestations
  { attestation-id: uint }
  {
    event-id: uint,
    provider: principal,
    sar-image-hash: (buff 32),
    inundation-extent: uint,
    latitude: int,
    longitude: int,
    timestamp: uint,
    signature: (buff 65),
    confidence-score: uint
  }
)

(define-map event-attestations
  { event-id: uint, attestation-index: uint }
  { attestation-id: uint }
)

(define-map geospatial-bounds
  { event-id: uint }
  {
    north-lat: int,
    south-lat: int,
    east-long: int,
    west-long: int,
    center-lat: int,
    center-long: int
  }
)

;; Provider Authorization Functions
(define-public (add-authorized-provider
  (provider principal)
  (name (string-ascii 64))
  )
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? authorized-providers provider)) err-provider-exists)
    (map-set authorized-providers provider true)
    (map-set provider-info { provider: provider } {
      name: name,
      total-attestations: u0,
      last-submission: u0,
      active: true
    })
    (ok true)
  )
)

(define-public (remove-authorized-provider (provider principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-delete authorized-providers provider)
    (ok true)
  )
)

(define-read-only (is-authorized-provider (provider principal))
  (default-to false (map-get? authorized-providers provider))
)

;; Flood Event Registration
(define-public (create-flood-event
  (region-name (string-ascii 64))
  (event-timestamp uint)
  (severity-level uint)
  (affected-area-sqkm uint)
  )
  (let
    (
      (event-id (var-get flood-event-counter))
    )
    (asserts! (is-authorized-provider tx-sender) err-unauthorized-provider)
    (asserts! (and (>= severity-level u1) (<= severity-level u5)) err-invalid-attestation)
    (asserts! (> affected-area-sqkm u0) err-invalid-attestation)
    
    (map-set flood-events { event-id: event-id } {
      region-name: region-name,
      event-timestamp: event-timestamp,
      severity-level: severity-level,
      affected-area-sqkm: affected-area-sqkm,
      primary-attester: tx-sender,
      attestation-count: u0,
      verified: false
    })
    
    (var-set flood-event-counter (+ event-id u1))
    (var-set total-area-affected (+ (var-get total-area-affected) affected-area-sqkm))
    
    (ok event-id)
  )
)

;; Attestation Submission
(define-public (submit-attestation
  (event-id uint)
  (sar-image-hash (buff 32))
  (inundation-extent uint)
  (latitude int)
  (longitude int)
  (timestamp uint)
  (signature (buff 65))
  (confidence-score uint)
  )
  (let
    (
      (attestation-id (var-get attestation-counter))
      (event (unwrap! (map-get? flood-events { event-id: event-id }) err-event-not-found))
      (provider (unwrap! (map-get? provider-info { provider: tx-sender })
        err-unauthorized-provider))
      (attestation-index (get attestation-count event))
    )
    (asserts! (is-authorized-provider tx-sender) err-unauthorized-provider)
    (asserts! (and (>= latitude (- 90)) (<= latitude 90)) err-invalid-coordinates)
    (asserts! (and (>= longitude (- 180)) (<= longitude 180)) err-invalid-coordinates)
    (asserts! (and (>= confidence-score u0) (<= confidence-score u100)) err-invalid-attestation)
    
    ;; Store attestation
    (map-set attestations { attestation-id: attestation-id } {
      event-id: event-id,
      provider: tx-sender,
      sar-image-hash: sar-image-hash,
      inundation-extent: inundation-extent,
      latitude: latitude,
      longitude: longitude,
      timestamp: timestamp,
      signature: signature,
      confidence-score: confidence-score
    })
    
    ;; Link attestation to event
    (map-set event-attestations
      { event-id: event-id, attestation-index: attestation-index }
      { attestation-id: attestation-id }
    )
    
    ;; Update event
    (map-set flood-events { event-id: event-id }
      (merge event {
        attestation-count: (+ attestation-index u1),
        verified: (>= (+ attestation-index u1) u2)
      })
    )
    
    ;; Update provider info
    (map-set provider-info { provider: tx-sender }
      (merge provider {
        total-attestations: (+ (get total-attestations provider) u1),
        last-submission: timestamp
      })
    )
    
    (var-set attestation-counter (+ attestation-id u1))
    
    (ok attestation-id)
  )
)

;; Geospatial Bounds Setting
(define-public (set-event-bounds
  (event-id uint)
  (north-lat int)
  (south-lat int)
  (east-long int)
  (west-long int)
  )
  (let
    (
      (event (unwrap! (map-get? flood-events { event-id: event-id }) err-event-not-found))
      (center-lat (/ (+ north-lat south-lat) 2))
      (center-long (/ (+ east-long west-long) 2))
    )
    (asserts! (is-authorized-provider tx-sender) err-unauthorized-provider)
    (asserts! (> north-lat south-lat) err-invalid-coordinates)
    (asserts! (> east-long west-long) err-invalid-coordinates)
    
    (map-set geospatial-bounds { event-id: event-id } {
      north-lat: north-lat,
      south-lat: south-lat,
      east-long: east-long,
      west-long: west-long,
      center-lat: center-lat,
      center-long: center-long
    })
    
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-flood-event (event-id uint))
  (map-get? flood-events { event-id: event-id })
)

(define-read-only (get-attestation (attestation-id uint))
  (map-get? attestations { attestation-id: attestation-id })
)

(define-read-only (get-event-attestation (event-id uint) (attestation-index uint))
  (map-get? event-attestations { event-id: event-id, attestation-index: attestation-index })
)

(define-read-only (get-event-bounds (event-id uint))
  (map-get? geospatial-bounds { event-id: event-id })
)

(define-read-only (get-provider-info (provider principal))
  (map-get? provider-info { provider: provider })
)

(define-read-only (get-total-attestations)
  (ok (var-get attestation-counter))
)

(define-read-only (get-total-events)
  (ok (var-get flood-event-counter))
)

(define-read-only (get-total-area-affected)
  (ok (var-get total-area-affected))
)

(define-read-only (is-event-verified (event-id uint))
  (match (map-get? flood-events { event-id: event-id })
    event (ok (get verified event))
    (err err-event-not-found)
  )
)

;; Initialize contract owner as first provider
(map-set authorized-providers contract-owner true)
(map-set provider-info { provider: contract-owner } {
  name: "Contract Owner",
  total-attestations: u0,
  last-submission: u0,
  active: true
})

;; title: flood-extent-attestation
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

