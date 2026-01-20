;; AuditChain: Verifiable E-Voting with Voter Receipts
;; A secure, end-to-end verifiable voting system

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ELECTION-NOT-FOUND (err u101))
(define-constant ERR-ELECTION-CLOSED (err u102))
(define-constant ERR-ELECTION-ACTIVE (err u103))
(define-constant ERR-ALREADY-VOTED (err u104))
(define-constant ERR-NOT-ELIGIBLE (err u105))
(define-constant ERR-INVALID-CANDIDATE (err u106))
(define-constant ERR-RECEIPT-NOT-FOUND (err u107))

;; Contract owner
(define-data-var contract-owner principal tx-sender)

;; Election counter
(define-data-var election-counter uint u0)

;; Election structure
(define-map elections
  { election-id: uint }
  {
    title: (string-ascii 100),
    admin: principal,
    start-block: uint,
    end-block: uint,
    is-active: bool,
    total-votes: uint
  }
)

;; Candidates for each election
(define-map candidates
  { election-id: uint, candidate-id: uint }
  {
    name: (string-ascii 50),
    vote-count: uint
  }
)

;; Track eligible voters per election
(define-map eligible-voters
  { election-id: uint, voter: principal }
  { is-eligible: bool }
)

;; Track who has voted (prevent double voting)
(define-map has-voted
  { election-id: uint, voter: principal }
  { voted: bool, receipt-hash: (buff 32) }
)

;; Encrypted vote commitments (for verifiability)
(define-map vote-commitments
  { election-id: uint, commitment-id: uint }
  {
    commitment-hash: (buff 32),
    block-height: uint
  }
)

;; Vote commitment counter per election
(define-map commitment-counters
  { election-id: uint }
  { count: uint }
)

;; Read-only functions

(define-read-only (get-election (election-id uint))
  (map-get? elections { election-id: election-id })
)

(define-read-only (get-candidate (election-id uint) (candidate-id uint))
  (map-get? candidates { election-id: election-id, candidate-id: candidate-id })
)

(define-read-only (has-voter-voted (election-id uint) (voter principal))
  (default-to 
    { voted: false, receipt-hash: 0x00 }
    (map-get? has-voted { election-id: election-id, voter: voter })
  )
)

(define-read-only (is-voter-eligible (election-id uint) (voter principal))
  (default-to 
    { is-eligible: false }
    (map-get? eligible-voters { election-id: election-id, voter: voter })
  )
)

(define-read-only (get-receipt (election-id uint) (voter principal))
  (ok (get receipt-hash (has-voter-voted election-id voter)))
)

(define-read-only (verify-vote-recorded (election-id uint) (commitment-id uint) (expected-hash (buff 32)))
  (match (map-get? vote-commitments { election-id: election-id, commitment-id: commitment-id })
    commitment (ok (is-eq (get commitment-hash commitment) expected-hash))
    (ok false)
  )
)

;; Administrative functions

(define-public (create-election (title (string-ascii 100)) (start-block uint) (end-block uint))
  (let
    (
      (new-id (+ (var-get election-counter) u1))
    )
    (asserts! (> end-block start-block) ERR-NOT-AUTHORIZED)
    (map-set elections
      { election-id: new-id }
      {
        title: title,
        admin: tx-sender,
        start-block: start-block,
        end-block: end-block,
        is-active: true,
        total-votes: u0
      }
    )
    (map-set commitment-counters { election-id: new-id } { count: u0 })
    (var-set election-counter new-id)
    (ok new-id)
  )
)

(define-public (add-candidate (election-id uint) (candidate-id uint) (name (string-ascii 50)))
  (let
    (
      (election (unwrap! (get-election election-id) ERR-ELECTION-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get admin election)) ERR-NOT-AUTHORIZED)
    (asserts! (< stacks-block-height (get start-block election)) ERR-ELECTION-ACTIVE)
    (ok (map-set candidates
      { election-id: election-id, candidate-id: candidate-id }
      { name: name, vote-count: u0 }
    ))
  )
)

(define-public (register-voter (election-id uint) (voter principal))
  (let
    (
      (election (unwrap! (get-election election-id) ERR-ELECTION-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get admin election)) ERR-NOT-AUTHORIZED)
    (asserts! (< stacks-block-height (get start-block election)) ERR-ELECTION-ACTIVE)
    (ok (map-set eligible-voters
      { election-id: election-id, voter: voter }
      { is-eligible: true }
    ))
  )
)

(define-public (close-election (election-id uint))
  (let
    (
      (election (unwrap! (get-election election-id) ERR-ELECTION-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get admin election)) ERR-NOT-AUTHORIZED)
    (asserts! (>= stacks-block-height (get end-block election)) ERR-ELECTION-ACTIVE)
    (ok (map-set elections
      { election-id: election-id }
      (merge election { is-active: false })
    ))
  )
)

;; Voting function

(define-public (cast-vote (election-id uint) (candidate-id uint) (vote-hash (buff 32)))
  (let
    (
      (election (unwrap! (get-election election-id) ERR-ELECTION-NOT-FOUND))
      (candidate (unwrap! (get-candidate election-id candidate-id) ERR-INVALID-CANDIDATE))
      (voter-status (is-voter-eligible election-id tx-sender))
      (voted-status (has-voter-voted election-id tx-sender))
      (commitment-count (default-to { count: u0 } (map-get? commitment-counters { election-id: election-id })))
      (new-commitment-id (+ (get count commitment-count) u1))
      (receipt-hash (sha256 (concat (concat (unwrap-panic (to-consensus-buff? election-id)) (unwrap-panic (to-consensus-buff? tx-sender))) vote-hash)))
    )
    ;; Verify election is active
    (asserts! (get is-active election) ERR-ELECTION-CLOSED)
    (asserts! (>= stacks-block-height (get start-block election)) ERR-ELECTION-CLOSED)
    (asserts! (< stacks-block-height (get end-block election)) ERR-ELECTION-CLOSED)
    
    ;; Verify voter eligibility
    (asserts! (get is-eligible voter-status) ERR-NOT-ELIGIBLE)
    (asserts! (not (get voted voted-status)) ERR-ALREADY-VOTED)
    
    ;; Record the vote commitment
    (map-set vote-commitments
      { election-id: election-id, commitment-id: new-commitment-id }
      {
        commitment-hash: vote-hash,
        block-height: stacks-block-height
      }
    )
    
    ;; Update commitment counter
    (map-set commitment-counters
      { election-id: election-id }
      { count: new-commitment-id }
    )
    
    ;; Mark voter as having voted with receipt
    (map-set has-voted
      { election-id: election-id, voter: tx-sender }
      { voted: true, receipt-hash: receipt-hash }
    )
    
    ;; Increment candidate vote count
    (map-set candidates
      { election-id: election-id, candidate-id: candidate-id }
      (merge candidate { vote-count: (+ (get vote-count candidate) u1) })
    )
    
    ;; Increment total votes
    (map-set elections
      { election-id: election-id }
      (merge election { total-votes: (+ (get total-votes election) u1) })
    )
    
    (ok receipt-hash)
  )
)

;; Initialize contract
(begin
  (var-set contract-owner tx-sender)
)