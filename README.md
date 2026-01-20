# AuditChain: Verifiable E-Voting with Voter Receipts

AuditChain is a secure, end-to-end verifiable e-voting smart contract built on the Stacks blockchain using Clarity. It enables transparent elections while protecting voter privacy and preventing coercion.

## Features

### 🔒 Security & Privacy
- **End-to-End Verifiability**: Voters receive cryptographic receipts to verify their votes were recorded
- **Anti-Coercion Protection**: Vote hashes prevent coercion while maintaining verifiability
- **Double-Voting Prevention**: Each voter can only cast one vote per election
- **Voter Eligibility Controls**: Only pre-registered voters can participate

### ✅ Transparency
- **Public Audit Trail**: All vote commitments stored on-chain with block heights
- **Verifiable Results**: Anyone can verify vote counts and election integrity
- **Tamper-Proof**: Immutable blockchain storage prevents vote manipulation

### ⏰ Time-Bound Elections
- Elections have defined start and end blocks
- Votes only accepted during active periods
- Automatic enforcement of election schedules

## How It Works

### Vote Commitment System

1. **Voter casts vote**: Submits candidate choice + vote hash
2. **Receipt generated**: Unique receipt hash = SHA256(election-id + voter + vote-hash)
3. **Commitment stored**: Vote hash stored on-chain with commitment ID
4. **Verification**: Voter can verify their vote was recorded using receipt

This system ensures:
- Votes cannot be traced to individual voters
- Receipts prove a vote was recorded without revealing the choice
- Vote selling is prevented (receipts can't prove WHO you voted for to a third party)

## Contract Functions

### Administrative Functions

#### `create-election`
Creates a new election.

**Parameters:**
- `title` (string-ascii 100): Election title
- `start-block` (uint): Block height when voting starts
- `end-block` (uint): Block height when voting ends

**Returns:** Election ID

```clarity
(contract-call? .AuditChain create-election "2026 Board Election" u1000 u2000)
```

#### `add-candidate`
Adds a candidate to an election (before it starts).

**Parameters:**
- `election-id` (uint): Election identifier
- `candidate-id` (uint): Unique candidate identifier
- `name` (string-ascii 50): Candidate name

```clarity
(contract-call? .AuditChain add-candidate u1 u1 "Alice Johnson")
(contract-call? .AuditChain add-candidate u1 u2 "Bob Smith")
```

#### `register-voter`
Registers an eligible voter (before election starts).

**Parameters:**
- `election-id` (uint): Election identifier
- `voter` (principal): Voter's principal address

```clarity
(contract-call? .AuditChain register-voter u1 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

#### `close-election`
Closes an election after end-block (admin only).

**Parameters:**
- `election-id` (uint): Election identifier

```clarity
(contract-call? .AuditChain close-election u1)
```

### Voting Functions

#### `cast-vote`
Casts a vote in an election.

**Parameters:**
- `election-id` (uint): Election identifier
- `candidate-id` (uint): Chosen candidate
- `vote-hash` (buff 32): Cryptographic hash for verification

**Returns:** Receipt hash for vote verification

```clarity
(contract-call? .AuditChain cast-vote u1 u2 0x1234567890abcdef...)
```

### Read-Only Functions

#### `get-election`
Retrieves election details.

```clarity
(contract-call? .AuditChain get-election u1)
```

#### `get-candidate`
Retrieves candidate information and vote count.

```clarity
(contract-call? .AuditChain get-candidate u1 u2)
```

#### `has-voter-voted`
Checks if a voter has already voted.

```clarity
(contract-call? .AuditChain has-voter-voted u1 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

#### `is-voter-eligible`
Checks if a voter is eligible to vote.

```clarity
(contract-call? .AuditChain is-voter-eligible u1 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

#### `get-receipt`
Retrieves a voter's receipt hash.

```clarity
(contract-call? .AuditChain get-receipt u1 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

#### `verify-vote-recorded`
Verifies if a vote commitment was recorded.

**Parameters:**
- `election-id` (uint): Election identifier
- `commitment-id` (uint): Commitment identifier
- `expected-hash` (buff 32): Expected vote hash

```clarity
(contract-call? .AuditChain verify-vote-recorded u1 u5 0x1234567890abcdef...)
```

## Election Workflow

### 1. Setup Phase

```clarity
;; Create election
(contract-call? .AuditChain create-election "City Mayor Election" u1000 u5000)
;; Returns: (ok u1)

;; Add candidates
(contract-call? .AuditChain add-candidate u1 u1 "Alice Johnson")
(contract-call? .AuditChain add-candidate u1 u2 "Bob Smith")
(contract-call? .AuditChain add-candidate u1 u3 "Carol White")

;; Register voters
(contract-call? .AuditChain register-voter u1 'ST1...)
(contract-call? .AuditChain register-voter u1 'ST2...)
(contract-call? .AuditChain register-voter u1 'ST3...)
```

### 2. Voting Phase

```clarity
;; Voter generates vote hash (off-chain)
;; vote-hash = SHA256(random-nonce + candidate-id)

;; Cast vote
(contract-call? .AuditChain cast-vote u1 u2 0xabc123...)
;; Returns: (ok 0x7f8e9d...) <- receipt hash
```

### 3. Verification Phase

```clarity
;; Voter verifies their vote was recorded
(contract-call? .AuditChain verify-vote-recorded u1 u5 0xabc123...)
;; Returns: (ok true)

;; Anyone can check results
(contract-call? .AuditChain get-candidate u1 u2)
;; Returns: { name: "Bob Smith", vote-count: u42 }
```

### 4. Closing Phase

```clarity
;; Admin closes election after end-block
(contract-call? .AuditChain close-election u1)
```

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller not authorized for action |
| u101 | ERR-ELECTION-NOT-FOUND | Election does not exist |
| u102 | ERR-ELECTION-CLOSED | Election is not active |
| u103 | ERR-ELECTION-ACTIVE | Cannot modify active election |
| u104 | ERR-ALREADY-VOTED | Voter has already cast a vote |
| u105 | ERR-NOT-ELIGIBLE | Voter not registered for election |
| u106 | ERR-INVALID-CANDIDATE | Candidate does not exist |
| u107 | ERR-RECEIPT-NOT-FOUND | Receipt not found |

## Security Considerations

### Vote Hash Generation

Generate vote hashes off-chain using strong randomness:

```javascript
// Example (JavaScript)
const crypto = require('crypto');
const nonce = crypto.randomBytes(32);
const candidateId = 2;
const voteHash = crypto.createHash('sha256')
  .update(Buffer.concat([nonce, Buffer.from([candidateId])]))
  .digest();
```

### Receipt Storage

Voters should:
1. **Save their receipt hash** immediately after voting
2. **Store vote-hash and nonce** securely off-chain
3. **Verify** their vote was recorded using the receipt

### Anti-Coercion Properties

- Receipt proves a vote was cast, not WHO was voted for
- Vote hashes are cryptographically random
- No way to prove your vote choice to a coercer
- Commitment system prevents vote tracking

## Deployment

### Prerequisites
- Stacks blockchain node
- Clarinet (for testing)
- Stacks wallet

### Deploy Steps

1. **Test locally:**
```bash
clarinet test
```

2. **Deploy to testnet:**
```bash
clarinet deploy --testnet
```

3. **Deploy to mainnet:**
```bash
clarinet deploy --mainnet
```

## Testing

Example test suite structure:

```clarity
;; Test election creation
;; Test candidate addition
;; Test voter registration
;; Test valid vote casting
;; Test double-vote prevention
;; Test eligibility enforcement
;; Test time-bound voting
;; Test receipt verification
```

## Use Cases

- **Corporate Board Elections**: Shareholder voting with verifiable results
- **DAO Governance**: Decentralized organization decision-making
- **Student Government**: Campus elections with transparent counting
- **Community Voting**: Local decision-making and referendums
- **Association Elections**: Professional or social organization leadership

## Limitations

- Vote hashes must be generated off-chain
- Voters responsible for storing their own receipts
- Election results are public (vote counts visible)
- No built-in identity verification (handled externally)

## Future Enhancements

- Multi-choice voting (ranked choice, approval voting)
- Weighted voting (token-based voting power)
- Delegate voting (proxy votes)
- Anonymous credential integration
- Zero-knowledge proof integration

## Contributing

Contributions welcome! Please submit pull requests or open issues for bugs and feature requests.