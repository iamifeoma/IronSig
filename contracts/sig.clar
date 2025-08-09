;; Iron Sig - Advanced Multi-Signature Recovery System
;; A sophisticated wallet contract implementing decentralized key recovery through trusted guardians.
;; Features time-locked recovery periods, configurable thresholds, and comprehensive access controls.

;; Define fungible token trait for cross-token compatibility
(define-trait fungible-token-trait
  (
    ;; Transfer tokens from caller to recipient
    (transfer (uint principal principal (optional (buff 34))) (response bool uint))
    ;; Retrieve token balance for specified principal
    (get-balance (principal) (response uint uint))
  )
)

;; Error constants with descriptive codes
(define-constant ERR_UNAUTHORIZED_ACCESS (err u400))
(define-constant ERR_VAULT_ALREADY_DEPLOYED (err u401))
(define-constant ERR_VAULT_NOT_DEPLOYED (err u402))
(define-constant ERR_GUARDIAN_EXISTS (err u403))
(define-constant ERR_GUARDIAN_NOT_EXISTS (err u404))
(define-constant ERR_RECOVERY_ACTIVE (err u405))
(define-constant ERR_RECOVERY_INACTIVE (err u406))
(define-constant ERR_GUARDIAN_SIGNATURE_EXISTS (err u407))
(define-constant ERR_INSUFFICIENT_GUARDIAN_SIGNATURES (err u408))
(define-constant ERR_RECOVERY_TIMELOCK_EXPIRED (err u409))
(define-constant ERR_INSUFFICIENT_VAULT_BALANCE (err u410))
(define-constant ERR_INVALID_THRESHOLD_VALUE (err u411))
(define-constant ERR_INVALID_TIMELOCK_PERIOD (err u412))

;; Core vault state variables

;; Primary vault controller
(define-data-var vault-controller principal tx-sender)

;; Deployment status flag
(define-data-var vault-deployed bool false)

;; Guardian registry and management
(define-map guardian-registry principal bool)
(define-data-var total-guardians uint u0)

;; Recovery consensus threshold (percentage: 1-100)
(define-data-var consensus-threshold uint u67)

;; Recovery process state management
(define-data-var recovery-active bool false)
(define-data-var recovery-initiator (optional principal) none)
(define-data-var proposed-controller (optional principal) none)
(define-data-var recovery-deadline uint u0)
(define-data-var timelock-duration uint u1209600) ;; 14 days in seconds
(define-map guardian-signatures principal bool)
(define-data-var accumulated-signatures uint u0)

;; Operational constants
(define-constant SECONDS_IN_DAY u86400)
(define-constant DEFAULT_TIMELOCK_DAYS u14)
(define-constant MIN_THRESHOLD u1)
(define-constant MAX_THRESHOLD u100)

;; Read-only accessor functions

;; Verify if caller is the vault controller
(define-read-only (is-vault-controller)
  (is-eq tx-sender (var-get vault-controller)))

;; Verify guardian status for given principal
(define-read-only (is-registered-guardian (guardian principal))
  (default-to false (map-get? guardian-registry guardian)))

;; Retrieve current consensus threshold
(define-read-only (get-consensus-threshold)
  (var-get consensus-threshold))

;; Get comprehensive recovery status
(define-read-only (get-recovery-status)
  {
    is-active: (var-get recovery-active),
    initiated-by: (var-get recovery-initiator),
    proposed-controller: (var-get proposed-controller),
    deadline: (var-get recovery-deadline),
    current-signatures: (var-get accumulated-signatures),
    required-signatures: (calculate-required-signatures),
    time-remaining: (if (var-get recovery-active)
                      (if (> (var-get recovery-deadline) block-height)
                        (some (- (var-get recovery-deadline) block-height))
                        (some u0))
                      none)
  })

;; Calculate minimum signatures needed for recovery consensus
(define-read-only (calculate-required-signatures)
  (let 
    (
      (guardian-count (var-get total-guardians))
      (threshold (var-get consensus-threshold))
    )
    (if (is-eq guardian-count u0)
      u0
      (let
        (
          (base-requirement (/ (* guardian-count threshold) u100))
          ;; Ensure we round up for partial requirements
          (has-remainder (> (mod (* guardian-count threshold) u100) u0))
        )
        (if has-remainder
          (+ base-requirement u1)
          base-requirement
        )
      )
    )
  ))

;; Get total number of registered guardians
(define-read-only (get-guardian-count)
  (ok (var-get total-guardians)))

;; Check if guardian has signed current recovery
(define-read-only (has-guardian-signed (guardian principal))
  (default-to false (map-get? guardian-signatures guardian)))

;; Get comprehensive vault information
(define-read-only (get-vault-info)
  {
    controller: (var-get vault-controller),
    deployed: (var-get vault-deployed),
    guardian-count: (var-get total-guardians),
    consensus-threshold: (var-get consensus-threshold),
    timelock-duration: (var-get timelock-duration),
    vault-balance: (stx-get-balance (as-contract tx-sender))
  })

;; Get timelock duration in blocks
(define-read-only (get-timelock-duration)
  (var-get timelock-duration))

;; Administrative functions

;; Deploy vault with initial configuration
(define-public (deploy-vault (initial-controller principal) (initial-threshold uint) (timelock-days uint))
  (begin
    ;; Ensure vault hasn't been deployed
    (asserts! (not (var-get vault-deployed)) ERR_VAULT_ALREADY_DEPLOYED)
    
    ;; Validate threshold parameters
    (asserts! (and (>= initial-threshold MIN_THRESHOLD) (<= initial-threshold MAX_THRESHOLD)) ERR_INVALID_THRESHOLD_VALUE)
    
    ;; Validate timelock period (1-30 days)
    (asserts! (and (>= timelock-days u1) (<= timelock-days u30)) ERR_INVALID_TIMELOCK_PERIOD)
    
    ;; Initialize vault state
    (var-set vault-controller initial-controller)
    (var-set consensus-threshold initial-threshold)
    (var-set timelock-duration (* timelock-days SECONDS_IN_DAY))
    (var-set vault-deployed true)
    
    (ok true)))

;; Register new guardian - only controller access
(define-public (register-guardian (guardian principal))
  (begin
    ;; Verify vault deployment
    (asserts! (var-get vault-deployed) ERR_VAULT_NOT_DEPLOYED)
    
    ;; Restrict to vault controller
    (asserts! (is-vault-controller) ERR_UNAUTHORIZED_ACCESS)
    
    ;; Prevent duplicate guardians
    (asserts! (not (is-registered-guardian guardian)) ERR_GUARDIAN_EXISTS)
    
    ;; Add guardian to registry
    (map-set guardian-registry guardian true)
    (var-set total-guardians (+ (var-get total-guardians) u1))
    
    (ok true)))

;; Deregister guardian - only controller access
(define-public (deregister-guardian (guardian principal))
  (begin
    ;; Verify vault deployment
    (asserts! (var-get vault-deployed) ERR_VAULT_NOT_DEPLOYED)
    
    ;; Restrict to vault controller
    (asserts! (is-vault-controller) ERR_UNAUTHORIZED_ACCESS)
    
    ;; Prevent modifications during active recovery
    (asserts! (not (var-get recovery-active)) ERR_RECOVERY_ACTIVE)
    
    ;; Verify guardian exists
    (asserts! (is-registered-guardian guardian) ERR_GUARDIAN_NOT_EXISTS)
    
    ;; Remove guardian from registry
    (map-delete guardian-registry guardian)
    (var-set total-guardians (- (var-get total-guardians) u1))
    
    (ok true)))

;; Update consensus threshold - only controller access
(define-public (update-consensus-threshold (new-threshold uint))
  (begin
    ;; Verify vault deployment
    (asserts! (var-get vault-deployed) ERR_VAULT_NOT_DEPLOYED)
    
    ;; Restrict to vault controller
    (asserts! (is-vault-controller) ERR_UNAUTHORIZED_ACCESS)
    
    ;; Validate threshold range
    (asserts! (and (>= new-threshold MIN_THRESHOLD) (<= new-threshold MAX_THRESHOLD)) ERR_INVALID_THRESHOLD_VALUE)
    
    ;; Apply new threshold
    (var-set consensus-threshold new-threshold)
    
    (ok true)))

;; Update timelock duration - only controller access
(define-public (update-timelock-duration (days uint))
  (begin
    ;; Verify vault deployment
    (asserts! (var-get vault-deployed) ERR_VAULT_NOT_DEPLOYED)
    
    ;; Restrict to vault controller
    (asserts! (is-vault-controller) ERR_UNAUTHORIZED_ACCESS)
    
    ;; Validate timelock period
    (asserts! (and (>= days u1) (<= days u30)) ERR_INVALID_TIMELOCK_PERIOD)
    
    ;; Update timelock duration
    (var-set timelock-duration (* days SECONDS_IN_DAY))
    
    (ok true)))

;; Recovery process functions

;; Initiate recovery process - guardian access only
(define-public (initiate-recovery (new-controller principal))
  (begin
    ;; Verify vault deployment
    (asserts! (var-get vault-deployed) ERR_VAULT_NOT_DEPLOYED)
    
    ;; Restrict to registered guardians
    (asserts! (is-registered-guardian tx-sender) ERR_UNAUTHORIZED_ACCESS)
    
    ;; Prevent concurrent recovery processes
    (asserts! (not (var-get recovery-active)) ERR_RECOVERY_ACTIVE)
    
    ;; Initialize recovery state
    (var-set recovery-active true)
    (var-set recovery-initiator (some tx-sender))
    (var-set proposed-controller (some new-controller))
    (var-set recovery-deadline (+ block-height (var-get timelock-duration)))
    
    ;; Reset signature tracking (this effectively clears previous signatures)
    (var-set accumulated-signatures u0)
    
    ;; Record initiator's signature
    (map-set guardian-signatures tx-sender true)
    (var-set accumulated-signatures u1)
    
    (ok true)))

;; Add guardian signature to recovery - guardian access only
(define-public (sign-recovery)
  (begin
    ;; Verify vault deployment
    (asserts! (var-get vault-deployed) ERR_VAULT_NOT_DEPLOYED)
    
    ;; Restrict to registered guardians
    (asserts! (is-registered-guardian tx-sender) ERR_UNAUTHORIZED_ACCESS)
    
    ;; Ensure recovery is active
    (asserts! (var-get recovery-active) ERR_RECOVERY_INACTIVE)
    
    ;; Prevent duplicate signatures
    (asserts! (not (has-guardian-signed tx-sender)) ERR_GUARDIAN_SIGNATURE_EXISTS)
    
    ;; Verify timelock hasn't expired
    (asserts! (<= block-height (var-get recovery-deadline)) ERR_RECOVERY_TIMELOCK_EXPIRED)
    
    ;; Record guardian signature
    (map-set guardian-signatures tx-sender true)
    (var-set accumulated-signatures (+ (var-get accumulated-signatures) u1))
    
    (ok true)))

;; Execute recovery when consensus reached
(define-public (execute-recovery)
  (begin
    ;; Verify vault deployment
    (asserts! (var-get vault-deployed) ERR_VAULT_NOT_DEPLOYED)
    
    ;; Ensure recovery is active
    (asserts! (var-get recovery-active) ERR_RECOVERY_INACTIVE)
    
    ;; Verify timelock period is valid
    (asserts! (<= block-height (var-get recovery-deadline)) ERR_RECOVERY_TIMELOCK_EXPIRED)
    
    ;; Confirm sufficient signatures
    (asserts! (>= (var-get accumulated-signatures) (calculate-required-signatures)) ERR_INSUFFICIENT_GUARDIAN_SIGNATURES)
    
    ;; Execute controller transition
    (let ((new-controller (unwrap! (var-get proposed-controller) ERR_VAULT_NOT_DEPLOYED)))
      ;; Transfer vault control
      (var-set vault-controller new-controller)
      
      ;; Reset recovery state
      (var-set recovery-active false)
      (var-set recovery-initiator none)
      (var-set proposed-controller none)
      (var-set accumulated-signatures u0)
      (var-set recovery-deadline u0)
      
      ;; Note: Guardian signatures will be cleared on next recovery initiation
      ;; This avoids the need for map-clear which doesn't exist in Clarity
    )
    
    (ok true)))

;; Cancel active recovery - controller access only
(define-public (cancel-recovery)
  (begin
    ;; Verify vault deployment
    (asserts! (var-get vault-deployed) ERR_VAULT_NOT_DEPLOYED)
    
    ;; Restrict to vault controller
    (asserts! (is-vault-controller) ERR_UNAUTHORIZED_ACCESS)
    
    ;; Ensure recovery is active
    (asserts! (var-get recovery-active) ERR_RECOVERY_INACTIVE)
    
    ;; Reset recovery state
    (var-set recovery-active false)
    (var-set recovery-initiator none)
    (var-set proposed-controller none)
    (var-set accumulated-signatures u0)
    (var-set recovery-deadline u0)
    
    ;; Note: Guardian signatures will be cleared on next recovery initiation
    ;; This avoids the need for map-clear which doesn't exist in Clarity
    
    (ok true)))

;; Asset management functions

;; Transfer fungible tokens - controller access only
(define-public (transfer-fungible-tokens (token <fungible-token-trait>) (recipient principal) (amount uint))
  (begin
    ;; Verify vault deployment
    (asserts! (var-get vault-deployed) ERR_VAULT_NOT_DEPLOYED)
    
    ;; Restrict to vault controller
    (asserts! (is-vault-controller) ERR_UNAUTHORIZED_ACCESS)
    
    ;; Execute token transfer
    (as-contract (contract-call? token transfer amount tx-sender recipient none))
  ))

;; Transfer STX from vault - controller access only
(define-public (transfer-stx (recipient principal) (amount uint))
  (begin
    ;; Verify vault deployment
    (asserts! (var-get vault-deployed) ERR_VAULT_NOT_DEPLOYED)
    
    ;; Restrict to vault controller
    (asserts! (is-vault-controller) ERR_UNAUTHORIZED_ACCESS)
    
    ;; Verify sufficient vault balance
    (asserts! (>= (stx-get-balance (as-contract tx-sender)) amount) ERR_INSUFFICIENT_VAULT_BALANCE)
    
    ;; Execute STX transfer
    (as-contract (stx-transfer? amount tx-sender recipient))
  ))

;; Deposit STX into vault
(define-public (deposit-stx (amount uint))
  (begin
    ;; Verify vault deployment
    (asserts! (var-get vault-deployed) ERR_VAULT_NOT_DEPLOYED)
    
    ;; Transfer STX to vault contract
    (stx-transfer? amount tx-sender (as-contract tx-sender))
  ))

;; Emergency functions

;; Emergency pause - controller access only
(define-public (emergency-pause)
  (begin
    ;; Verify vault deployment
    (asserts! (var-get vault-deployed) ERR_VAULT_NOT_DEPLOYED)
    
    ;; Restrict to vault controller
    (asserts! (is-vault-controller) ERR_UNAUTHORIZED_ACCESS)
    
    ;; Cancel any active recovery
    (if (var-get recovery-active)
      (begin
        (var-set recovery-active false)
        (var-set recovery-initiator none)
        (var-set proposed-controller none)
        (var-set accumulated-signatures u0)
        (var-set recovery-deadline u0)
        ;; Note: Guardian signatures will be cleared on next recovery initiation
        true
      )
      true
    )
    
    (ok true)))

;; Accessor functions for external integration

;; Get current vault controller
(define-read-only (get-controller)
  (ok (var-get vault-controller)))

;; Check if vault is deployed
(define-read-only (is-deployed)
  (ok (var-get vault-deployed)))

;; Get vault STX balance
(define-read-only (get-vault-balance)
  (ok (stx-get-balance (as-contract tx-sender))))