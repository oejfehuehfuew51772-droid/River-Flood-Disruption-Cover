;; Upstream Flow Oracle Contract
;; Monitors river discharge rates and water levels using gauge data and satellite altimetry
;; Validates data integrity from authorized oracle providers
;; Triggers alerts when discharge levels exceed parametric thresholds

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-unauthorized-oracle (err u101))
(define-constant err-invalid-reading (err u102))
(define-constant err-station-not-found (err u103))
(define-constant err-threshold-exceeded (err u104))
(define-constant err-oracle-exists (err u105))
(define-constant err-station-exists (err u106))

;; Data Variables
(define-data-var alert-count uint u0)
(define-data-var total-readings uint u0)

;; Data Maps
(define-map authorized-oracles principal bool)
(define-map monitoring-stations
  { station-id: uint }
  {
    name: (string-ascii 64),
    location: (string-ascii 128),
    discharge-threshold: uint,
    altitude-threshold: uint,
    active: bool,
    last-reading-height: uint,
    last-reading-time: uint
  }
)

(define-map flow-readings
  { station-id: uint, reading-id: uint }
  {
    discharge-rate: uint,
    water-altitude: uint,
    timestamp: uint,
    oracle: principal,
    alert-triggered: bool
  }
)

(define-map station-reading-counter { station-id: uint } { count: uint })

(define-map oracle-activity
  { oracle: principal }
  {
    total-submissions: uint,
    last-submission: uint,
    active: bool
  }
)

;; Authorization Functions
(define-public (add-authorized-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? authorized-oracles oracle)) err-oracle-exists)
    (map-set authorized-oracles oracle true)
    (map-set oracle-activity { oracle: oracle } {
      total-submissions: u0,
      last-submission: u0,
      active: true
    })
    (ok true)
  )
)

(define-public (remove-authorized-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-delete authorized-oracles oracle)
    (ok true)
  )
)

(define-read-only (is-authorized-oracle (oracle principal))
  (default-to false (map-get? authorized-oracles oracle))
)

;; Monitoring Station Management
(define-public (register-station 
  (station-id uint)
  (name (string-ascii 64))
  (location (string-ascii 128))
  (discharge-threshold uint)
  (altitude-threshold uint)
  )
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? monitoring-stations { station-id: station-id })) err-station-exists)
    (map-set monitoring-stations { station-id: station-id } {
      name: name,
      location: location,
      discharge-threshold: discharge-threshold,
      altitude-threshold: altitude-threshold,
      active: true,
      last-reading-height: u0,
      last-reading-time: u0
    })
    (map-set station-reading-counter { station-id: station-id } { count: u0 })
    (ok true)
  )
)

(define-public (update-station-thresholds
  (station-id uint)
  (discharge-threshold uint)
  (altitude-threshold uint)
  )
  (let
    (
      (station (unwrap! (map-get? monitoring-stations { station-id: station-id }) err-station-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set monitoring-stations { station-id: station-id }
      (merge station {
        discharge-threshold: discharge-threshold,
        altitude-threshold: altitude-threshold
      })
    )
    (ok true)
  )
)

(define-public (deactivate-station (station-id uint))
  (let
    (
      (station (unwrap! (map-get? monitoring-stations { station-id: station-id }) err-station-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set monitoring-stations { station-id: station-id }
      (merge station { active: false })
    )
    (ok true)
  )
)

;; Flow Reading Submission
(define-public (submit-flow-reading
  (station-id uint)
  (discharge-rate uint)
  (water-altitude uint)
  (timestamp uint)
  )
  (let
    (
      (station (unwrap! (map-get? monitoring-stations { station-id: station-id }) err-station-not-found))
      (counter (default-to { count: u0 } (map-get? station-reading-counter { station-id: station-id })))
      (reading-id (get count counter))
      (alert (or 
        (>= discharge-rate (get discharge-threshold station))
        (>= water-altitude (get altitude-threshold station))
      ))
      (oracle-info (default-to { total-submissions: u0, last-submission: u0, active: true }
        (map-get? oracle-activity { oracle: tx-sender })))
    )
    (asserts! (is-authorized-oracle tx-sender) err-unauthorized-oracle)
    (asserts! (get active station) err-station-not-found)
    (asserts! (and (> discharge-rate u0) (> water-altitude u0)) err-invalid-reading)
    
    ;; Store the reading
    (map-set flow-readings
      { station-id: station-id, reading-id: reading-id }
      {
        discharge-rate: discharge-rate,
        water-altitude: water-altitude,
        timestamp: timestamp,
        oracle: tx-sender,
        alert-triggered: alert
      }
    )
    
    ;; Update counters
    (map-set station-reading-counter { station-id: station-id } { count: (+ reading-id u1) })
    (var-set total-readings (+ (var-get total-readings) u1))
    
    ;; Update station last reading
    (map-set monitoring-stations { station-id: station-id }
      (merge station {
        last-reading-height: water-altitude,
        last-reading-time: timestamp
      })
    )
    
    ;; Update oracle activity
    (map-set oracle-activity { oracle: tx-sender }
      {
        total-submissions: (+ (get total-submissions oracle-info) u1),
        last-submission: timestamp,
        active: true
      }
    )
    
    ;; Increment alert counter if threshold exceeded
    (if alert
      (var-set alert-count (+ (var-get alert-count) u1))
      true
    )
    
    (ok { reading-id: reading-id, alert-triggered: alert })
  )
)

;; Read-only Functions
(define-read-only (get-station-info (station-id uint))
  (map-get? monitoring-stations { station-id: station-id })
)

(define-read-only (get-flow-reading (station-id uint) (reading-id uint))
  (map-get? flow-readings { station-id: station-id, reading-id: reading-id })
)

(define-read-only (get-station-reading-count (station-id uint))
  (default-to { count: u0 } (map-get? station-reading-counter { station-id: station-id }))
)

(define-read-only (get-oracle-activity (oracle principal))
  (map-get? oracle-activity { oracle: oracle })
)

(define-read-only (get-total-alerts)
  (ok (var-get alert-count))
)

(define-read-only (get-total-readings)
  (ok (var-get total-readings))
)

(define-read-only (check-threshold-breach (station-id uint) (reading-id uint))
  (match (map-get? flow-readings { station-id: station-id, reading-id: reading-id })
    reading (ok (get alert-triggered reading))
    (err err-invalid-reading)
  )
)

;; Initialize contract owner as first oracle
(map-set authorized-oracles contract-owner true)
(map-set oracle-activity { oracle: contract-owner } {
  total-submissions: u0,
  last-submission: u0,
  active: true
})

;; title: upstream-flow-oracle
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

