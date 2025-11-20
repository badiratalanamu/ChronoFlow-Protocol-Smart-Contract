;; ChronoFlow Protocol
;; Enables continuous value transfer over time with flexible claim mechanics

;; Renamed contract name and constants with more sophisticated naming
(define-constant ADMIN_AUTHORITY tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_FLOW_NOT_FOUND (err u101))
(define-constant ERR_INSUFFICIENT_BALANCE (err u102))
(define-constant ERR_INVALID_PARAMS (err u103))
(define-constant ERR_FLOW_ENDED (err u104))
(define-constant ERR_FLOW_TERMINATED (err u105))
(define-constant ERR_NOTHING_TO_CLAIM (err u106))
(define-constant ERR_ALREADY_EXISTS (err u107))
(define-constant MIN_DURATION u1)
(define-constant MIN_AMOUNT u1000)

;; Renamed data variables with domain-specific terminology
(define-data-var flow_identifier_counter uint u0)
(define-data-var service_charge_basis_points uint u100) ;; 1% = 100 basis points
(define-data-var accumulated_service_charges uint u0)

;; Renamed data maps and their fields with thematic names
(define-map active_flows
  uint
  {
    flow_initiator: principal,
    flow_beneficiary: principal,
    scheduled_amount: uint,
    rate_per_epoch: uint,
    genesis_epoch: uint,
    terminus_epoch: uint,
    claimed_amount: uint,
    is_terminated: bool,
    collateral_reserve: uint
  }
)

(define-map initiator_flows principal (list 100 uint))
(define-map beneficiary_flows principal (list 100 uint))

;; Renamed read-only functions with new naming convention
(define-read-only (retrieve_flow (flow_id uint))
  (map-get? active_flows flow_id)
)

(define-read-only (fetch_initiator_flows (initiator principal))
  (default-to (list) (map-get? initiator_flows initiator))
)

(define-read-only (fetch_beneficiary_flows (beneficiary principal))
  (default-to (list) (map-get? beneficiary_flows beneficiary))
)

(define-read-only (compute_available_claim (flow_id uint))
  (match (map-get? active_flows flow_id)
    flow
      (let (
        (current_epoch block-height)
        (elapsed_epochs (if (> current_epoch (get terminus_epoch flow))
                          (- (get terminus_epoch flow) (get genesis_epoch flow))
                          (if (> current_epoch (get genesis_epoch flow))
                            (- current_epoch (get genesis_epoch flow))
                            u0)))
        (accrued (* elapsed_epochs (get rate_per_epoch flow)))
        (available (- accrued (get claimed_amount flow)))
      )
      (if (get is_terminated flow)
        (ok (- (get collateral_reserve flow) (get claimed_amount flow)))
        (ok available)))
    ERR_FLOW_NOT_FOUND
  )
)

(define-read-only (inspect_flow_status (flow_id uint))
  (match (map-get? active_flows flow_id)
    flow
      (ok {
        active: (and (>= block-height (get genesis_epoch flow))
                    (< block-height (get terminus_epoch flow))
                    (not (get is_terminated flow))),
        progress: (if (>= block-height (get terminus_epoch flow))
                    u10000
                    (/ (* (- block-height (get genesis_epoch flow)) u10000)
                       (- (get terminus_epoch flow) (get genesis_epoch flow)))),
        claimed_percent: (/ (* (get claimed_amount flow) u10000) (get scheduled_amount flow))
      })
    ERR_FLOW_NOT_FOUND
  )
)

(define-read-only (query_service_charge)
  (var-get service_charge_basis_points)
)

(define-read-only (query_accumulated_charges)
  (var-get accumulated_service_charges)
)

(define-read-only (query_next_flow_id)
  (var-get flow_identifier_counter)
)

;; Renamed private functions with new naming
(define-private (compute_service_charge (amount uint))
  (/ (* amount (var-get service_charge_basis_points)) u10000)
)

(define-private (register_initiator_flow (initiator principal) (flow_id uint))
  (let ((current_list (default-to (list) (map-get? initiator_flows initiator))))
    (map-set initiator_flows initiator (unwrap-panic (as-max-len? (append current_list flow_id) u100)))
  )
)

(define-private (register_beneficiary_flow (beneficiary principal) (flow_id uint))
  (let ((current_list (default-to (list) (map-get? beneficiary_flows beneficiary))))
    (map-set beneficiary_flows beneficiary (unwrap-panic (as-max-len? (append current_list flow_id) u100)))
  )
)

;; Renamed public functions with domain-specific names
(define-public (initiate_flow (beneficiary principal) (scheduled_amount uint) (duration uint))
  (let (
    (flow_id (var-get flow_identifier_counter))
    (genesis_epoch block-height)
    (terminus_epoch (+ block-height duration))
    (service_fee (compute_service_charge scheduled_amount))
    (total_deposit (+ scheduled_amount service_fee))
    (rate_per_epoch (/ scheduled_amount duration))
  )
  (asserts! (> duration MIN_DURATION) ERR_INVALID_PARAMS)
  (asserts! (>= scheduled_amount MIN_AMOUNT) ERR_INVALID_PARAMS)
  (asserts! (not (is-eq beneficiary tx-sender)) ERR_INVALID_PARAMS)
  (asserts! (> rate_per_epoch u0) ERR_INVALID_PARAMS)
  
  (try! (stx-transfer? total_deposit tx-sender (as-contract tx-sender)))
  
  (map-set active_flows flow_id {
    flow_initiator: tx-sender,
    flow_beneficiary: beneficiary,
    scheduled_amount: scheduled_amount,
    rate_per_epoch: rate_per_epoch,
    genesis_epoch: genesis_epoch,
    terminus_epoch: terminus_epoch,
    claimed_amount: u0,
    is_terminated: false,
    collateral_reserve: scheduled_amount
  })
  
  (register_initiator_flow tx-sender flow_id)
  (register_beneficiary_flow beneficiary flow_id)
  (var-set flow_identifier_counter (+ flow_id u1))
  (var-set accumulated_service_charges (+ (var-get accumulated_service_charges) service_fee))
  
  (ok flow_id))
)

(define-public (claim_earnings (flow_id uint))
  (let (
    (flow (unwrap! (map-get? active_flows flow_id) ERR_FLOW_NOT_FOUND))
    (claimable_result (unwrap! (compute_available_claim flow_id) ERR_FLOW_NOT_FOUND))
  )
  (asserts! (is-eq tx-sender (get flow_beneficiary flow)) ERR_UNAUTHORIZED)
  (asserts! (> claimable_result u0) ERR_NOTHING_TO_CLAIM)
  
  (try! (as-contract (stx-transfer? claimable_result tx-sender (get flow_beneficiary flow))))
  
  (map-set active_flows flow_id (merge flow {
    claimed_amount: (+ (get claimed_amount flow) claimable_result)
  }))
  
  (ok claimable_result))
)

(define-public (terminate_flow (flow_id uint))
  (let (
    (flow (unwrap! (map-get? active_flows flow_id) ERR_FLOW_NOT_FOUND))
    (claimable_result (unwrap! (compute_available_claim flow_id) ERR_FLOW_NOT_FOUND))
    (refund_amount (- (get collateral_reserve flow) (get claimed_amount flow) claimable_result))
  )
  (asserts! (is-eq tx-sender (get flow_initiator flow)) ERR_UNAUTHORIZED)
  (asserts! (not (get is_terminated flow)) ERR_FLOW_TERMINATED)
  (asserts! (< block-height (get terminus_epoch flow)) ERR_FLOW_ENDED)
  
  (if (> claimable_result u0)
    (try! (as-contract (stx-transfer? claimable_result tx-sender (get flow_beneficiary flow))))
    true
  )
  
  (if (> refund_amount u0)
    (try! (as-contract (stx-transfer? refund_amount tx-sender (get flow_initiator flow))))
    true
  )
  
  (map-set active_flows flow_id (merge flow {
    is_terminated: true,
    claimed_amount: (+ (get claimed_amount flow) claimable_result)
  }))
  
  (ok {claimed: claimable_result, refunded: refund_amount}))
)

(define-public (claim_multiple_earnings (flow_ids (list 20 uint)))
  (ok (map claim_single_earning flow_ids))
)

(define-private (claim_single_earning (flow_id uint))
  (match (claim_earnings flow_id)
    success success
    error u0
  )
)

(define-public (adjust_service_charge (new_fee uint))
  (begin
    (asserts! (is-eq tx-sender ADMIN_AUTHORITY) ERR_UNAUTHORIZED)
    (asserts! (<= new_fee u1000) ERR_INVALID_PARAMS) ;; Max 10%
    (var-set service_charge_basis_points new_fee)
    (ok true))
)

(define-public (collect_service_charges)
  (let ((accumulated_fees (var-get accumulated_service_charges)))
    (asserts! (is-eq tx-sender ADMIN_AUTHORITY) ERR_UNAUTHORIZED)
    (asserts! (> accumulated_fees u0) ERR_NOTHING_TO_CLAIM)
    (try! (as-contract (stx-transfer? accumulated_fees tx-sender ADMIN_AUTHORITY)))
    (var-set accumulated_service_charges u0)
    (ok accumulated_fees))
)

(define-public (augment_flow (flow_id uint) (additional_amount uint))
  (let (
    (flow (unwrap! (map-get? active_flows flow_id) ERR_FLOW_NOT_FOUND))
    (additional_fee (compute_service_charge additional_amount))
    (total_deposit (+ additional_amount additional_fee))
  )
  (asserts! (is-eq tx-sender (get flow_initiator flow)) ERR_UNAUTHORIZED)
  (asserts! (not (get is_terminated flow)) ERR_FLOW_TERMINATED)
  (asserts! (>= additional_amount MIN_AMOUNT) ERR_INVALID_PARAMS)
  
  (try! (stx-transfer? total_deposit tx-sender (as-contract tx-sender)))
  
  (map-set active_flows flow_id (merge flow {
    scheduled_amount: (+ (get scheduled_amount flow) additional_amount),
    collateral_reserve: (+ (get collateral_reserve flow) additional_amount)
  }))
  
  (var-set accumulated_service_charges (+ (var-get accumulated_service_charges) additional_fee))
  (ok true))
)
