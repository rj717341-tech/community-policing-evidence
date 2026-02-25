;; Community Policing Evidence Storage Smart Contract
;; Allows public upload of verifiable incident evidence with hashes stored on-chain

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-invalid-hash (err u105))
(define-constant err-empty-string (err u106))
(define-constant err-not-officer (err u107))
(define-constant err-already-officer (err u108))

;; Evidence status types
(define-constant status-submitted u1)
(define-constant status-under-review u2)
(define-constant status-verified u3)
(define-constant status-disputed u4)
(define-constant status-archived u5)

;; Data Variables
(define-data-var evidence-counter uint u0)
(define-data-var custody-log-counter uint u0)

;; Data Maps
(define-map evidence-records
  uint
  {
    evidence-hash: (buff 32),
    submitter: principal,
    submission-time: uint,
    incident-type: (string-ascii 50),
    location: (string-ascii 100),
    description: (string-utf8 500),
    status: uint,
    assigned-officer: (optional principal),
    verification-time: (optional uint),
    file-type: (string-ascii 20)
  }
)

(define-map evidence-by-hash
  (buff 32)
  uint
)

(define-map authorized-officers
  principal
  {
    badge-number: (string-ascii 20),
    authorized-at: uint,
    active: bool
  }
)

(define-map custody-chain
  uint
  {
    evidence-id: uint,
    handler: principal,
    action: (string-ascii 50),
    timestamp: uint,
    notes: (string-utf8 200)
  }
)

(define-map submitter-evidence-count
  principal
  uint
)

(define-map officer-case-count
  principal
  uint
)

;; Private Functions

(define-private (is-valid-status (status uint))
  (or 
    (is-eq status status-submitted)
    (is-eq status status-under-review)
    (is-eq status status-verified)
    (is-eq status status-disputed)
    (is-eq status status-archived)
  )
)

(define-private (is-officer (account principal))
  (match (map-get? authorized-officers account)
    officer (get active officer)
    false
  )
)

(define-private (increment-submitter-count (submitter principal))
  (let
    (
      (current-count (default-to u0 (map-get? submitter-evidence-count submitter)))
    )
    (map-set submitter-evidence-count submitter (+ current-count u1))
  )
)

(define-private (increment-officer-count (officer principal))
  (let
    (
      (current-count (default-to u0 (map-get? officer-case-count officer)))
    )
    (map-set officer-case-count officer (+ current-count u1))
  )
)

(define-private (add-custody-log (evidence-id uint) (action (string-ascii 50)) (notes (string-utf8 200)))
  (let
    (
      (log-id (+ (var-get custody-log-counter) u1))
    )
    (map-set custody-chain log-id {
      evidence-id: evidence-id,
      handler: tx-sender,
      action: action,
      timestamp: stacks-block-height,
      notes: notes
    })
    (var-set custody-log-counter log-id)
    (ok log-id)
  )
)

;; Public Functions

;; Submit new evidence
(define-public (submit-evidence 
  (evidence-hash (buff 32))
  (incident-type (string-ascii 50))
  (location (string-ascii 100))
  (description (string-utf8 500))
  (file-type (string-ascii 20))
)
  (let
    (
      (evidence-id (+ (var-get evidence-counter) u1))
    )
    ;; Validate inputs
    (asserts! (> (len evidence-hash) u0) err-invalid-hash)
    (asserts! (> (len incident-type) u0) err-empty-string)
    (asserts! (> (len location) u0) err-empty-string)
    (asserts! (is-none (map-get? evidence-by-hash evidence-hash)) err-already-exists)
    
    ;; Store evidence record
    (map-set evidence-records evidence-id {
      evidence-hash: evidence-hash,
      submitter: tx-sender,
      submission-time: stacks-block-height,
      incident-type: incident-type,
      location: location,
      description: description,
      status: status-submitted,
      assigned-officer: none,
      verification-time: none,
      file-type: file-type
    })
    
    ;; Map hash to ID
    (map-set evidence-by-hash evidence-hash evidence-id)
    
    ;; Update counters
    (var-set evidence-counter evidence-id)
    (increment-submitter-count tx-sender)
    
    ;; Add to custody chain
    (unwrap-panic (add-custody-log evidence-id "SUBMITTED" u"Evidence uploaded to blockchain"))
    
    (ok evidence-id)
  )
)

;; Assign officer to evidence
(define-public (assign-officer (evidence-id uint) (officer principal))
  (let
    (
      (evidence (unwrap! (map-get? evidence-records evidence-id) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-officer officer) err-not-officer)
    
    ;; Update evidence record
    (map-set evidence-records evidence-id (merge evidence {
      assigned-officer: (some officer)
    }))
    
    ;; Update officer case count
    (increment-officer-count officer)
    
    ;; Add to custody chain
    (unwrap-panic (add-custody-log evidence-id "ASSIGNED" u"Officer assigned to review evidence"))
    
    (ok true)
  )
)

;; Update evidence status
(define-public (update-status (evidence-id uint) (new-status uint) (notes (string-utf8 200)))
  (let
    (
      (evidence (unwrap! (map-get? evidence-records evidence-id) err-not-found))
    )
    (asserts! (is-officer tx-sender) err-unauthorized)
    (asserts! (is-valid-status new-status) err-invalid-status)
    
    ;; Update status and verification time if verified
    (if (is-eq new-status status-verified)
      (map-set evidence-records evidence-id (merge evidence {
        status: new-status,
        verification-time: (some stacks-block-height)
      }))
      (map-set evidence-records evidence-id (merge evidence {
        status: new-status
      }))
    )
    
    ;; Add to custody chain
    (unwrap-panic (add-custody-log evidence-id "STATUS_UPDATE" notes))
    
    (ok true)
  )
)

;; Authorize new officer
(define-public (authorize-officer (officer principal) (badge-number (string-ascii 20)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> (len badge-number) u0) err-empty-string)
    (asserts! (is-none (map-get? authorized-officers officer)) err-already-officer)
    
    (map-set authorized-officers officer {
      badge-number: badge-number,
      authorized-at: stacks-block-height,
      active: true
    })
    
    (ok true)
  )
)

;; Revoke officer authorization
(define-public (revoke-officer (officer principal))
  (let
    (
      (officer-data (unwrap! (map-get? authorized-officers officer) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set authorized-officers officer (merge officer-data {
      active: false
    }))
    
    (ok true)
  )
)

;; Add note to custody chain
(define-public (add-evidence-note (evidence-id uint) (notes (string-utf8 200)))
  (let
    (
      (evidence (unwrap! (map-get? evidence-records evidence-id) err-not-found))
    )
    (asserts! (is-officer tx-sender) err-unauthorized)
    
    (unwrap-panic (add-custody-log evidence-id "NOTE_ADDED" notes))
    
    (ok true)
  )
)

;; Read-only Functions

;; Get evidence by ID
(define-read-only (get-evidence (evidence-id uint))
  (map-get? evidence-records evidence-id)
)

;; Get evidence ID by hash
(define-read-only (get-evidence-id-by-hash (evidence-hash (buff 32)))
  (map-get? evidence-by-hash evidence-hash)
)

;; Verify evidence hash exists
(define-read-only (verify-evidence-hash (evidence-hash (buff 32)))
  (is-some (map-get? evidence-by-hash evidence-hash))
)

;; Get officer info
(define-read-only (get-officer-info (officer principal))
  (map-get? authorized-officers officer)
)

;; Check if address is authorized officer
(define-read-only (check-is-officer (account principal))
  (is-officer account)
)

;; Get custody log entry
(define-read-only (get-custody-log (log-id uint))
  (map-get? custody-chain log-id)
)

;; Get total evidence count
(define-read-only (get-total-evidence-count)
  (var-get evidence-counter)
)

;; Get total custody logs
(define-read-only (get-total-custody-logs)
  (var-get custody-log-counter)
)

;; Get submitter evidence count
(define-read-only (get-submitter-count (submitter principal))
  (default-to u0 (map-get? submitter-evidence-count submitter))
)

;; Get officer case count
(define-read-only (get-officer-case-count (officer principal))
  (default-to u0 (map-get? officer-case-count officer))
)

;; Get contract owner
(define-read-only (get-contract-owner)
  contract-owner
)

;; Get evidence status
(define-read-only (get-evidence-status (evidence-id uint))
  (match (map-get? evidence-records evidence-id)
    evidence (some (get status evidence))
    none
  )
)

;; Get evidence submitter
(define-read-only (get-evidence-submitter (evidence-id uint))
  (match (map-get? evidence-records evidence-id)
    evidence (some (get submitter evidence))
    none
  )
)

;; Get assigned officer for evidence
(define-read-only (get-assigned-officer (evidence-id uint))
  (match (map-get? evidence-records evidence-id)
    evidence (get assigned-officer evidence)
    none
  )
)

;; Batch verification - check multiple hashes
(define-read-only (batch-verify-hashes (hash-list (list 10 (buff 32))))
  (map verify-evidence-hash hash-list)
)

;; Get evidence metadata
(define-read-only (get-evidence-metadata (evidence-id uint))
  (match (map-get? evidence-records evidence-id)
    evidence (some {
      incident-type: (get incident-type evidence),
      location: (get location evidence),
      submission-time: (get submission-time evidence),
      status: (get status evidence)
    })
    none
  )
)

;; title: evidence-storage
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

