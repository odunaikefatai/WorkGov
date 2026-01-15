;; title: WorkGov
;; version: 1.0.0
;; summary: Workplace democracy protocol for union contract ratification and employment voting
;; description: Enables secure union contract ratification and employment decision voting
;;              through on-chain member verification and batch vote aggregation

;; ==================== CONSTANTS ====================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ALREADY-MEMBER (err u101))
(define-constant ERR-NOT-MEMBER (err u102))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u103))
(define-constant ERR-VOTING-CLOSED (err u104))
(define-constant ERR-ALREADY-VOTED (err u105))
(define-constant ERR-INVALID-PROPOSAL-TYPE (err u106))
(define-constant ERR-VOTING-NOT-ENDED (err u107))
(define-constant ERR-PROPOSAL-ALREADY-FINALIZED (err u108))
(define-constant ERR-INVALID-DURATION (err u109))
(define-constant ERR-BATCH-EMPTY (err u110))
(define-constant ERR-MEMBER-NOT-FOUND (err u111))

;; Proposal types
(define-constant PROPOSAL-TYPE-CONTRACT-RATIFICATION u1)
(define-constant PROPOSAL-TYPE-EMPLOYMENT-DECISION u2)
(define-constant PROPOSAL-TYPE-POLICY-CHANGE u3)
(define-constant PROPOSAL-TYPE-OFFICER-ELECTION u4)

;; Voting options
(define-constant VOTE-FOR u1)
(define-constant VOTE-AGAINST u2)
(define-constant VOTE-ABSTAIN u3)

;; Governance parameters
(define-constant MIN-VOTING-DURATION u144) ;; ~1 day in blocks (assuming ~10 min blocks)
(define-constant MAX-VOTING-DURATION u4320) ;; ~30 days in blocks
(define-constant QUORUM-PERCENTAGE u50) ;; 50% quorum required
(define-constant APPROVAL-THRESHOLD u66) ;; 66% approval needed for contract ratification

;; ==================== DATA VARIABLES ====================

;; Contract administrator (union leadership)
(define-data-var contract-admin principal tx-sender)

;; Proposal counter
(define-data-var proposal-counter uint u0)

;; Total registered members
(define-data-var total-members uint u0)

;; ==================== DATA MAPS ====================

;; Union member registry with verification status
(define-map members
    principal
    {
        member-id: uint,
        joined-at: uint,
        is-active: bool,
        voting-weight: uint,
        department: (string-ascii 64)
    }
)

;; Member ID to principal lookup
(define-map member-ids uint principal)

;; Proposals for voting
(define-map proposals
    uint
    {
        proposer: principal,
        title: (string-ascii 128),
        description: (string-utf8 1024),
        proposal-type: uint,
        created-at: uint,
        voting-ends-at: uint,
        votes-for: uint,
        votes-against: uint,
        votes-abstain: uint,
        total-voting-weight: uint,
        is-finalized: bool,
        is-approved: bool,
        document-hash: (optional (buff 32))
    }
)

;; Track individual votes
(define-map votes
    { proposal-id: uint, voter: principal }
    {
        vote-option: uint,
        voting-weight: uint,
        voted-at: uint
    }
)

;; Authorized administrators who can add members
(define-map authorized-admins principal bool)

;; ==================== PRIVATE FUNCTIONS ====================

;; Check if caller is admin
(define-private (is-admin (caller principal))
    (or
        (is-eq caller (var-get contract-admin))
        (default-to false (map-get? authorized-admins caller))
    )
)

;; Check if principal is an active member
(define-private (is-active-member (who principal))
    (match (map-get? members who)
        member (get is-active member)
        false
    )
)

;; Check if voting is still open for a proposal
(define-private (is-voting-open (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal (and
            (not (get is-finalized proposal))
            (<= stacks-block-height (get voting-ends-at proposal))
        )
        false
    )
)

;; Calculate if quorum is met
(define-private (quorum-met (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal
            (let (
                (total-votes (+ (+ (get votes-for proposal) (get votes-against proposal)) (get votes-abstain proposal)))
                (required-votes (/ (* (var-get total-members) QUORUM-PERCENTAGE) u100))
            )
                (>= total-votes required-votes)
            )
        false
    )
)

;; Calculate if approval threshold is met
(define-private (approval-met (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal
            (let (
                (total-decisive-votes (+ (get votes-for proposal) (get votes-against proposal)))
            )
                (if (> total-decisive-votes u0)
                    (>= (/ (* (get votes-for proposal) u100) total-decisive-votes) APPROVAL-THRESHOLD)
                    false
                )
            )
        false
    )
)

;; ==================== PUBLIC FUNCTIONS ====================

;; Initialize an authorized admin
(define-public (add-authorized-admin (admin principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-NOT-AUTHORIZED)
        (ok (map-set authorized-admins admin true))
    )
)

;; Remove an authorized admin
(define-public (remove-authorized-admin (admin principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-NOT-AUTHORIZED)
        (ok (map-delete authorized-admins admin))
    )
)

;; Register a new union member (admin only)
(define-public (register-member (member principal) (department (string-ascii 64)))
    (let (
        (new-member-id (+ (var-get total-members) u1))
    )
        (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (is-none (map-get? members member)) ERR-ALREADY-MEMBER)

        (map-set members member {
            member-id: new-member-id,
            joined-at: stacks-block-height,
            is-active: true,
            voting-weight: u1,
            department: department
        })
        (map-set member-ids new-member-id member)
        (var-set total-members new-member-id)
        (ok new-member-id)
    )
)

;; Batch register multiple members
(define-public (batch-register-members (member-list (list 50 { member: principal, department: (string-ascii 64) })))
    (begin
        (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (> (len member-list) u0) ERR-BATCH-EMPTY)
        (ok (map register-single-member member-list))
    )
)

;; Helper for batch registration
(define-private (register-single-member (entry { member: principal, department: (string-ascii 64) }))
    (let (
        (member (get member entry))
        (department (get department entry))
        (new-member-id (+ (var-get total-members) u1))
    )
        (if (is-none (map-get? members member))
            (begin
                (map-set members member {
                    member-id: new-member-id,
                    joined-at: stacks-block-height,
                    is-active: true,
                    voting-weight: u1,
                    department: department
                })
                (map-set member-ids new-member-id member)
                (var-set total-members new-member-id)
                true
            )
            false
        )
    )
)

;; Deactivate a member (admin only)
(define-public (deactivate-member (member principal))
    (let (
        (member-data (unwrap! (map-get? members member) ERR-NOT-MEMBER))
    )
        (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
        (ok (map-set members member (merge member-data { is-active: false })))
    )
)

;; Reactivate a member (admin only)
(define-public (reactivate-member (member principal))
    (let (
        (member-data (unwrap! (map-get? members member) ERR-NOT-MEMBER))
    )
        (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
        (ok (map-set members member (merge member-data { is-active: true })))
    )
)

;; Create a new proposal (members only)
(define-public (create-proposal
    (title (string-ascii 128))
    (description (string-utf8 1024))
    (proposal-type uint)
    (voting-duration uint)
    (document-hash (optional (buff 32)))
)
    (let (
        (new-proposal-id (+ (var-get proposal-counter) u1))
        (voting-end-block (+ stacks-block-height voting-duration))
    )
        (asserts! (is-active-member tx-sender) ERR-NOT-MEMBER)
        (asserts! (and (>= voting-duration MIN-VOTING-DURATION) (<= voting-duration MAX-VOTING-DURATION)) ERR-INVALID-DURATION)
        (asserts! (and (>= proposal-type u1) (<= proposal-type u4)) ERR-INVALID-PROPOSAL-TYPE)

        (map-set proposals new-proposal-id {
            proposer: tx-sender,
            title: title,
            description: description,
            proposal-type: proposal-type,
            created-at: stacks-block-height,
            voting-ends-at: voting-end-block,
            votes-for: u0,
            votes-against: u0,
            votes-abstain: u0,
            total-voting-weight: u0,
            is-finalized: false,
            is-approved: false,
            document-hash: document-hash
        })
        (var-set proposal-counter new-proposal-id)
        (ok new-proposal-id)
    )
)

;; Cast a vote on a proposal
(define-public (cast-vote (proposal-id uint) (vote-option uint))
    (let (
        (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
        (member-data (unwrap! (map-get? members tx-sender) ERR-NOT-MEMBER))
        (voting-weight (get voting-weight member-data))
    )
        (asserts! (get is-active member-data) ERR-NOT-MEMBER)
        (asserts! (is-voting-open proposal-id) ERR-VOTING-CLOSED)
        (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender })) ERR-ALREADY-VOTED)
        (asserts! (and (>= vote-option u1) (<= vote-option u3)) ERR-INVALID-PROPOSAL-TYPE)

        ;; Record the vote
        (map-set votes
            { proposal-id: proposal-id, voter: tx-sender }
            {
                vote-option: vote-option,
                voting-weight: voting-weight,
                voted-at: stacks-block-height
            }
        )

        ;; Update proposal vote counts
        (map-set proposals proposal-id
            (merge proposal {
                votes-for: (if (is-eq vote-option VOTE-FOR)
                    (+ (get votes-for proposal) voting-weight)
                    (get votes-for proposal)),
                votes-against: (if (is-eq vote-option VOTE-AGAINST)
                    (+ (get votes-against proposal) voting-weight)
                    (get votes-against proposal)),
                votes-abstain: (if (is-eq vote-option VOTE-ABSTAIN)
                    (+ (get votes-abstain proposal) voting-weight)
                    (get votes-abstain proposal)),
                total-voting-weight: (+ (get total-voting-weight proposal) voting-weight)
            })
        )
        (ok true)
    )
)

;; Batch vote aggregation - allows processing multiple votes at once (admin only for gas efficiency)
(define-public (aggregate-batch-votes
    (proposal-id uint)
    (vote-entries (list 100 { voter: principal, vote-option: uint }))
)
    (let (
        (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
    )
        (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (not (get is-finalized proposal)) ERR-PROPOSAL-ALREADY-FINALIZED)
        (asserts! (> (len vote-entries) u0) ERR-BATCH-EMPTY)

        (ok (fold process-batch-vote vote-entries { proposal-id: proposal-id, processed: u0 }))
    )
)

;; Process individual vote in batch
(define-private (process-batch-vote
    (entry { voter: principal, vote-option: uint })
    (acc { proposal-id: uint, processed: uint })
)
    (let (
        (proposal-id (get proposal-id acc))
        (voter (get voter entry))
        (vote-option (get vote-option entry))
    )
        (match (map-get? members voter)
            member-data
                (if (and
                        (get is-active member-data)
                        (is-voting-open proposal-id)
                        (is-none (map-get? votes { proposal-id: proposal-id, voter: voter }))
                        (and (>= vote-option u1) (<= vote-option u3))
                    )
                    (let (
                        (voting-weight (get voting-weight member-data))
                        (proposal (unwrap-panic (map-get? proposals proposal-id)))
                    )
                        ;; Record vote
                        (map-set votes
                            { proposal-id: proposal-id, voter: voter }
                            {
                                vote-option: vote-option,
                                voting-weight: voting-weight,
                                voted-at: stacks-block-height
                            }
                        )
                        ;; Update proposal
                        (map-set proposals proposal-id
                            (merge proposal {
                                votes-for: (if (is-eq vote-option VOTE-FOR)
                                    (+ (get votes-for proposal) voting-weight)
                                    (get votes-for proposal)),
                                votes-against: (if (is-eq vote-option VOTE-AGAINST)
                                    (+ (get votes-against proposal) voting-weight)
                                    (get votes-against proposal)),
                                votes-abstain: (if (is-eq vote-option VOTE-ABSTAIN)
                                    (+ (get votes-abstain proposal) voting-weight)
                                    (get votes-abstain proposal)),
                                total-voting-weight: (+ (get total-voting-weight proposal) voting-weight)
                            })
                        )
                        { proposal-id: proposal-id, processed: (+ (get processed acc) u1) }
                    )
                    acc
                )
            acc
        )
    )
)

;; Finalize a proposal after voting ends
(define-public (finalize-proposal (proposal-id uint))
    (let (
        (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
    )
        (asserts! (> stacks-block-height (get voting-ends-at proposal)) ERR-VOTING-NOT-ENDED)
        (asserts! (not (get is-finalized proposal)) ERR-PROPOSAL-ALREADY-FINALIZED)

        (let (
            (is-approved (and (quorum-met proposal-id) (approval-met proposal-id)))
        )
            (map-set proposals proposal-id
                (merge proposal {
                    is-finalized: true,
                    is-approved: is-approved
                })
            )
            (ok { approved: is-approved, quorum-met: (quorum-met proposal-id) })
        )
    )
)

;; Transfer admin rights
(define-public (transfer-admin (new-admin principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-NOT-AUTHORIZED)
        (var-set contract-admin new-admin)
        (ok true)
    )
)

;; ==================== READ-ONLY FUNCTIONS ====================

;; Get member information
(define-read-only (get-member (member principal))
    (map-get? members member)
)

;; Get member by ID
(define-read-only (get-member-by-id (member-id uint))
    (match (map-get? member-ids member-id)
        member-principal (map-get? members member-principal)
        none
    )
)

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
    (map-get? proposals proposal-id)
)

;; Get vote information
(define-read-only (get-vote (proposal-id uint) (voter principal))
    (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Check if member has voted on a proposal
(define-read-only (has-voted (proposal-id uint) (voter principal))
    (is-some (map-get? votes { proposal-id: proposal-id, voter: voter }))
)

;; Get total member count
(define-read-only (get-total-members)
    (var-get total-members)
)

;; Get total proposal count
(define-read-only (get-proposal-count)
    (var-get proposal-counter)
)

;; Get current admin
(define-read-only (get-admin)
    (var-get contract-admin)
)

;; Check if address is authorized admin
(define-read-only (is-authorized-admin (admin principal))
    (default-to false (map-get? authorized-admins admin))
)

;; Get proposal voting status
(define-read-only (get-proposal-status (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal {
            exists: true,
            is-active: (and (not (get is-finalized proposal)) (<= stacks-block-height (get voting-ends-at proposal))),
            is-finalized: (get is-finalized proposal),
            is-approved: (get is-approved proposal),
            votes-for: (get votes-for proposal),
            votes-against: (get votes-against proposal),
            votes-abstain: (get votes-abstain proposal),
            blocks-remaining: (if (<= stacks-block-height (get voting-ends-at proposal))
                (- (get voting-ends-at proposal) stacks-block-height)
                u0
            )
        }
        {
            exists: false,
            is-active: false,
            is-finalized: false,
            is-approved: false,
            votes-for: u0,
            votes-against: u0,
            votes-abstain: u0,
            blocks-remaining: u0
        }
    )
)

;; Calculate current approval percentage for a proposal
(define-read-only (get-approval-percentage (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal
            (let (
                (total-decisive (+ (get votes-for proposal) (get votes-against proposal)))
            )
                (if (> total-decisive u0)
                    (/ (* (get votes-for proposal) u100) total-decisive)
                    u0
                )
            )
        u0
    )
)

;; Check if a proposal meets quorum
(define-read-only (check-quorum (proposal-id uint))
    (quorum-met proposal-id)
)

;; Get governance parameters
(define-read-only (get-governance-params)
    {
        min-voting-duration: MIN-VOTING-DURATION,
        max-voting-duration: MAX-VOTING-DURATION,
        quorum-percentage: QUORUM-PERCENTAGE,
        approval-threshold: APPROVAL-THRESHOLD
    }
)

;; Verify member is active and can vote
(define-read-only (can-vote (member principal) (proposal-id uint))
    (and
        (is-active-member member)
        (is-voting-open proposal-id)
        (not (has-voted proposal-id member))
    )
)
