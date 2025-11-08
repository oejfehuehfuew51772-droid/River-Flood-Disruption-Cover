# River Flood Disruption Cover

## Overview

River Flood Disruption Cover is a parametric insurance system built on Clarity smart contracts that provides automated coverage for riverine flooding impacts on transport, ports, and facilities. This decentralized solution eliminates traditional claims processing by triggering payouts based on verifiable on-chain data from oracles and attestation services.

## Description

This system implements parametric cover for riverine flooding disruption, designed to protect logistics operators, port facilities, and transportation corridors. By leveraging real-time hydrological data and satellite observations, the platform automatically determines when flooding events meet predefined thresholds and executes corresponding payouts without manual intervention.

## Architecture

The system is composed of three interconnected smart contracts:

### 1. Upstream Flow Oracle
- **Purpose**: Monitors river discharge rates and water levels using gauge data and satellite altimetry
- **Functionality**: 
  - Records threshold-based measurements from upstream monitoring stations
  - Validates data integrity from authorized oracle providers
  - Triggers alerts when discharge levels exceed parametric thresholds
  - Maintains historical flow data for trend analysis

### 2. Flood Extent Attestation
- **Purpose**: Provides cryptographically signed proof of flood extent using satellite imagery
- **Functionality**:
  - Processes SAR (Synthetic Aperture Radar) derived inundation maps
  - Stores signed snapshots of flood boundaries and affected areas
  - Verifies attestation signatures from authorized satellite data providers
  - Creates immutable records of flood events with geospatial data

### 3. Logistics Delay Payouts
- **Purpose**: Manages policy administration and executes automated payouts
- **Functionality**:
  - Registers coverage policies for specific routes, ports, or facilities
  - Calculates payout amounts based on flood severity and transit delays
  - Processes claims automatically when oracle and attestation data confirm events
  - Handles premium collection and fund management
  - Distributes compensation for port closures and corridor disruptions

## Key Features

- **Automated Payouts**: No claims adjusters needed - smart contracts execute payments when conditions are met
- **Transparent Operations**: All transactions and data sources are recorded on-chain
- **Real-time Monitoring**: Continuous data feeds from hydrological sensors and satellites
- **Parametric Coverage**: Pre-defined triggers eliminate disputes over coverage eligibility
- **Immutable Records**: Flood events and payouts are permanently recorded on the blockchain

## Use Cases

- **Port Operators**: Coverage for revenue loss during flood-induced closures
- **Logistics Companies**: Compensation for route delays and disruptions
- **Facility Managers**: Protection against operational downtime from flooding
- **Infrastructure Owners**: Coverage for access restrictions and asset damage

## Technology Stack

- **Blockchain**: Stacks (Bitcoin-anchored)
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Data Sources**: 
  - Hydrological gauge networks
  - Satellite altimetry systems
  - SAR satellite imagery
  - Authorized oracle providers

## How It Works

1. **Policy Creation**: Coverage holders register their routes/facilities and select coverage parameters
2. **Premium Payment**: Policyholders fund their coverage with STX tokens
3. **Continuous Monitoring**: Oracle contracts monitor river levels and flood extent data
4. **Event Detection**: When thresholds are exceeded, oracle data is recorded on-chain
5. **Attestation Verification**: Satellite-derived flood maps provide corroborating evidence
6. **Automatic Payout**: The payout contract validates conditions and releases funds
7. **Settlement**: Compensation is distributed to affected policyholders

## Benefits

- **Speed**: Instant payouts once conditions are verified
- **Trust**: Cryptographic proofs eliminate fraud and disputes
- **Cost Efficiency**: Reduced administrative overhead
- **Accessibility**: Open platform for parametric flood insurance
- **Reliability**: Bitcoin-secured settlement layer

## Getting Started

This project is built with Clarinet. To develop and test:

```bash
# Install dependencies
npm install

# Check contract syntax
clarinet check

# Run tests
npm test

# Deploy to testnet
clarinet deploy --testnet
```

## Contract Development

All smart contracts are written in Clarity and located in the `contracts/` directory. Each contract is designed to be independent with no cross-contract calls, ensuring simplicity and security.

## License

This project is open source and available for parametric insurance innovation.

## Contributing

Contributions are welcome! Please ensure all contracts pass `clarinet check` before submitting pull requests.

## Support

For questions about implementation or deployment, please open an issue in this repository.

---

**Note**: This is a parametric insurance system. Payouts are based on predefined triggers, not actual loss assessments. Always review policy parameters before purchasing coverage.
