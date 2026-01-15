# WorkGov

A workplace democracy protocol enabling secure union contract ratification and employment decision voting through on-chain member verification and batch vote aggregation on the Stacks blockchain.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage](#usage)
- [Contract Functions](#contract-functions)
- [Deployment](#deployment)
- [Security Notes](#security-notes)
- [License](#license)

## Overview

WorkGov is a decentralized governance protocol designed for workplace democracy. It enables unions and worker organizations to conduct transparent, verifiable voting on critical employment decisions including contract ratifications, policy changes, and officer elections. Built on the Stacks blockchain using Clarity smart contracts, WorkGov ensures immutable vote records while maintaining member privacy through on-chain verification.

## Features

### Member Management
- **Member Registration**: Administrators can register union members with department assignments
- **Batch Registration**: Efficiently onboard up to 50 members in a single transaction
- **Member Status Control**: Activate and deactivate members as employment status changes
- **Voting Weight System**: Configurable voting weights per member for proportional representation

### Proposal System
- **Multiple Proposal Types**: Support for four distinct proposal categories:
  - Contract Ratification (Type 1)
  - Employment Decisions (Type 2)
  - Policy Changes (Type 3)
  - Officer Elections (Type 4)
- **Configurable Voting Duration**: Flexible voting periods between 1 and 30 days
- **Document Hash Attachment**: Optional cryptographic hash linking for off-chain document verification

### Voting Mechanism
- **Three-Option Voting**: Members can vote For, Against, or Abstain
- **One Member One Vote**: Prevents duplicate voting through on-chain tracking
- **Batch Vote Aggregation**: Process up to 100 votes per transaction for gas efficiency
- **Real-Time Vote Tracking**: Monitor vote counts and approval percentages during active proposals

### Governance Controls
- **Quorum Requirements**: 50% minimum participation threshold
- **Approval Threshold**: 66% supermajority required for contract ratifications
- **Multi-Admin Support**: Delegate administrative privileges to multiple authorized principals
- **Transparent Finalization**: Anyone can finalize proposals after voting ends

## Technical Specifications

| Parameter | Value | Description |
|-----------|-------|-------------|
| Blockchain | Stacks | Bitcoin Layer 2 |
| Language | Clarity | Smart contract language |
| Min Voting Duration | 144 blocks | Approximately 1 day |
| Max Voting Duration | 4,320 blocks | Approximately 30 days |
| Quorum Percentage | 50% | Required participation |
| Approval Threshold | 66% | Required for passage |
| Max Batch Members | 50 | Per registration transaction |
| Max Batch Votes | 100 | Per aggregation transaction |

### Data Structures

**Member Record**
```clarity
{
    member-id: uint,
    joined-at: uint,
    is-active: bool,
    voting-weight: uint,
    department: (string-ascii 64)
}
```

**Proposal Record**
```clarity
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
```

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller lacks required permissions |
| u101 | ERR-ALREADY-MEMBER | Member already registered |
| u102 | ERR-NOT-MEMBER | Caller is not a registered member |
| u103 | ERR-PROPOSAL-NOT-FOUND | Proposal ID does not exist |
| u104 | ERR-VOTING-CLOSED | Voting period has ended |
| u105 | ERR-ALREADY-VOTED | Member has already voted on this proposal |
| u106 | ERR-INVALID-PROPOSAL-TYPE | Invalid proposal type specified |
| u107 | ERR-VOTING-NOT-ENDED | Cannot finalize before voting ends |
| u108 | ERR-PROPOSAL-ALREADY-FINALIZED | Proposal has already been finalized |
| u109 | ERR-INVALID-DURATION | Voting duration outside allowed range |
| u110 | ERR-BATCH-EMPTY | Empty batch provided |
| u111 | ERR-MEMBER-NOT-FOUND | Member not found in registry |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v1.0.0 or higher
- [Node.js](https://nodejs.org/) v16 or higher
- Git

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/WorkGov.git
cd WorkGov
```

2. Install dependencies:
```bash
cd WorkGov_contract
npm install
```

3. Verify Clarinet installation:
```bash
clarinet --version
```

4. Run contract checks:
```bash
clarinet check
```

5. Run tests:
```bash
clarinet test
```

Or using Vitest:
```bash
npm test
```

## Usage

### Starting a Local Development Environment

```bash
cd WorkGov_contract
clarinet console
```

### Example Workflows

#### Register a Union Member

```clarity
;; As contract admin
(contract-call? .WorkGov register-member 'ST1MEMBER... "Engineering")
```

#### Batch Register Members

```clarity
;; Register multiple members at once
(contract-call? .WorkGov batch-register-members
    (list
        { member: 'ST1MEMBER1..., department: "Engineering" }
        { member: 'ST1MEMBER2..., department: "Operations" }
        { member: 'ST1MEMBER3..., department: "Sales" }
    )
)
```

#### Create a Contract Ratification Proposal

```clarity
;; As a registered member
(contract-call? .WorkGov create-proposal
    "2024 Collective Bargaining Agreement"
    u"Proposal to ratify the new collective bargaining agreement negotiated with management covering wages, benefits, and working conditions for the 2024-2027 period."
    u1  ;; PROPOSAL-TYPE-CONTRACT-RATIFICATION
    u1008  ;; ~7 days voting period
    (some 0x1234567890abcdef...)  ;; Optional document hash
)
```

#### Cast a Vote

```clarity
;; As a registered active member
(contract-call? .WorkGov cast-vote u1 u1)  ;; Vote FOR on proposal 1

;; Vote options:
;; u1 = VOTE-FOR
;; u2 = VOTE-AGAINST
;; u3 = VOTE-ABSTAIN
```

#### Check Proposal Status

```clarity
(contract-call? .WorkGov get-proposal-status u1)
;; Returns: { exists, is-active, is-finalized, is-approved, votes-for, votes-against, votes-abstain, blocks-remaining }
```

#### Finalize a Proposal

```clarity
;; After voting period ends
(contract-call? .WorkGov finalize-proposal u1)
;; Returns: { approved: bool, quorum-met: bool }
```

## Contract Functions

### Administrative Functions

| Function | Access | Description |
|----------|--------|-------------|
| `add-authorized-admin` | Admin Only | Grant admin privileges to a principal |
| `remove-authorized-admin` | Admin Only | Revoke admin privileges |
| `transfer-admin` | Admin Only | Transfer primary admin role |
| `register-member` | Admin Only | Register a single new member |
| `batch-register-members` | Admin Only | Register up to 50 members |
| `deactivate-member` | Admin Only | Deactivate a member's voting rights |
| `reactivate-member` | Admin Only | Restore a member's voting rights |
| `aggregate-batch-votes` | Admin Only | Process up to 100 votes in batch |

### Member Functions

| Function | Access | Description |
|----------|--------|-------------|
| `create-proposal` | Active Members | Create a new voting proposal |
| `cast-vote` | Active Members | Vote on an active proposal |
| `finalize-proposal` | Anyone | Finalize a proposal after voting ends |

### Read-Only Functions

| Function | Description |
|----------|-------------|
| `get-member` | Get member details by principal |
| `get-member-by-id` | Get member details by member ID |
| `get-proposal` | Get full proposal details |
| `get-proposal-status` | Get proposal voting status summary |
| `get-vote` | Get a specific member's vote on a proposal |
| `has-voted` | Check if member has voted on a proposal |
| `can-vote` | Check if member can vote on a proposal |
| `get-total-members` | Get total registered member count |
| `get-proposal-count` | Get total proposal count |
| `get-admin` | Get current admin principal |
| `is-authorized-admin` | Check if principal is authorized admin |
| `get-approval-percentage` | Get current approval percentage |
| `check-quorum` | Check if quorum is met |
| `get-governance-params` | Get governance configuration |

## Deployment

### Testnet Deployment

1. Configure your deployment wallet in `settings/Devnet.toml`

2. Deploy to testnet:
```bash
clarinet deployments generate --testnet
clarinet deployments apply -p deployments/default.testnet-plan.yaml
```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`

2. Generate deployment plan:
```bash
clarinet deployments generate --mainnet
```

3. Review the deployment plan carefully

4. Deploy to mainnet:
```bash
clarinet deployments apply -p deployments/default.mainnet-plan.yaml
```

### Post-Deployment Setup

1. Verify contract deployment on explorer
2. Add authorized administrators:
```clarity
(contract-call? 'SP...<deployed-contract>.WorkGov add-authorized-admin 'SP...<admin-address>)
```
3. Begin member registration
4. Test with a non-binding proposal before conducting official votes

## Security Notes

### Access Control
- Only the contract administrator and authorized admins can register or modify members
- Only active members can create proposals and cast votes
- Admin transfer requires current admin authorization

### Voting Integrity
- Each member can only vote once per proposal
- Votes cannot be changed after casting
- Voting periods are enforced by block height, preventing manipulation
- Batch vote aggregation is admin-restricted to prevent unauthorized vote injection

### Best Practices
- Store document hashes for all contract ratification proposals to enable off-chain verification
- Use multi-admin setup to prevent single points of failure
- Regularly audit member lists and remove departed employees
- Test proposals on testnet before conducting binding votes
- Consider implementing a waiting period before newly registered members can vote on sensitive proposals

### Limitations
- Voting weights are fixed at registration and require admin action to modify
- No built-in delegation or proxy voting mechanism
- Proposals cannot be cancelled once created
- Block time estimates assume 10-minute Stacks blocks

### Audit Recommendations
- Conduct third-party smart contract audit before mainnet deployment
- Implement monitoring for unusual voting patterns
- Establish clear governance procedures for admin key management
- Document all proposal outcomes off-chain for legal compliance

## License

This project is licensed under the MIT License. See the LICENSE file for details.

---

For questions, issues, or contributions, please open an issue on the project repository.
