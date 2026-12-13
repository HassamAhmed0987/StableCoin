# Decentralized StableCoin (DSC)

A decentralized, collateral-backed stablecoin protocol built with **Solidity 0.8.19** and **Foundry**.

The protocol allows users to deposit approved crypto collateral, mint DSC against that collateral, repay/burn DSC, and redeem collateral. The `DSCEngine` enforces collateralization requirements through a health-factor system and supports liquidation of undercollateralized positions.

> **Status:** Educational/testnet project. Deployed and verified on Sepolia. This project has not been audited and is not intended for production use or real funds.

## Table of Contents

- [Overview](#overview)
- [How It Works](#how-it-works)
- [Features](#features)
- [Architecture](#architecture)
- [Tech Stack](#tech-stack)
- [Project Structure](#project-structure)
- [Prerequisites](#prerequisites)
- [Installation](#installation)
- [Environment Configuration](#environment-configuration)
- [Build and Test](#build-and-test)
- [Sepolia Deployment](#sepolia-deployment)
- [Deployed Contracts](#deployed-contracts)
- [Security Considerations](#security-considerations)
- [Limitations](#limitations)

## Overview

DSC (Decentralized StableCoin) is an ERC-20 token designed to be backed by crypto collateral rather than relying on a centralized issuer.

Users deposit supported collateral into the protocol and mint DSC subject to the protocol's collateralization rules. If a position becomes undercollateralized, another user can liquidate it according to the liquidation rules implemented by the engine.

The protocol currently supports:

- Wrapped Ether (WETH)
- Wrapped Bitcoin (WBTC)

Prices are obtained from Chainlink price feeds.

## How It Works

1. A user deposits an approved collateral token into `DSCEngine`.
2. The engine records the user's collateral balance.
3. The user mints DSC, provided the resulting position satisfies the minimum health-factor requirement.
4. The user can burn DSC to reduce their debt.
5. The user can redeem collateral, provided the resulting position remains sufficiently collateralized.
6. If a user's health factor falls below the minimum threshold, an eligible liquidator can repay part of the user's DSC debt and receive collateral with the configured liquidation bonus.

## Features

- ERC-20 stablecoin token (DSC).
- Collateral deposits and withdrawals/redemptions.
- DSC minting and burning.
- Collateral valuation using Chainlink price feeds.
- Health-factor calculation and enforcement.
- Liquidation with a configured 10% collateral bonus.
- Oracle freshness validation with a 3-hour timeout.
- Rejection of zero, stale, and future-dated oracle updates.
- Unit, fuzz, and invariant tests.

## Architecture

### `DecentralizedStableCoin.sol`

The DSC ERC-20 token contract.

- Uses OpenZeppelin ERC-20 and burnable functionality.
- Minting and burning are restricted to the contract owner.
- The deployment script transfers ownership to `DSCEngine`, allowing the engine to manage DSC supply.

### `DSCEngine.sol`

The protocol's core contract.

- Registers supported collateral tokens and their price feeds.
- Tracks collateral deposited by each user.
- Tracks DSC debt minted by each user.
- Calculates collateral value in USD.
- Calculates and enforces user health factors.
- Handles deposits, minting, burning, redemption, and liquidation.

### `OracleLib.sol`

A Chainlink oracle helper library.

- Reads the latest Chainlink round data.
- Rejects missing timestamps.
- Rejects timestamps in the future.
- Rejects incomplete rounds where `answeredInRound < roundId`.
- Rejects price updates older than the configured 3-hour timeout.

## Tech Stack

- **Solidity:** 0.8.19
- **Development framework:** Foundry
- **Token standard:** ERC-20
- **Libraries:** OpenZeppelin Contracts
- **Price feeds:** Chainlink AggregatorV3Interface
- **Network:** Ethereum Sepolia testnet

## Project Structure

```text
StableCoin/
├── lib/
│   ├── chainlink-evm/
│   ├── forge-std/
│   └── openzeppelin-contracts/
├── script/
│   └── DeployStablecoin.s.sol
├── src/
│   ├── libraries/
│   │   └── OracleLib.sol
│   ├── DecentralizedStableCoin.sol
│   └── DSCEngine.sol
├── test/
│   └── StablecoinTest.t.sol
├── .env.example
├── .gitignore
├── foundry.toml
├── remappings.txt
└── README.md
```

## Prerequisites

Install the following before setting up the project:

- [Git](https://git-scm.com/)
- [Foundry](https://getfoundry.sh/)
- A Sepolia RPC endpoint for testnet deployment.
- A wallet with Sepolia ETH for deployment and transaction gas.

## Installation

Clone the repository:

```bash
git clone git@github.com:HassamAhmed0987/StableCoin.git
cd StableCoin
```

Install dependencies if they are not already included:

```bash
forge install
```

Build the contracts:

```bash
forge build
```

## Environment Configuration

Create a local `.env` file in the project root. Do not commit this file.

```bash
SEPOLIA_RPC_URL=YOUR_SEPOLIA_RPC_URL
PRIVATE_KEY=YOUR_UNCOMPROMISED_WALLET_PRIVATE_KEY
```

Load the variables in a Bash shell:

```bash
set -a
source .env
set +a
```

Never publish your private key, seed phrase, or RPC credentials. Use a dedicated testnet wallet and keep secrets out of Git.

## Build and Test

Build:

```bash
forge build
```

Run the complete test suite:

```bash
forge test -vv
```

Run coverage:

```bash
forge coverage
```

The latest recorded test run for this project:

- **32** tests in `StablecoinTest`
- **1** invariant test
- **33 total tests passed**
- **0 failed**
- Invariant test: **256 runs / 128,000 calls**

The test suite includes unit tests, fuzz tests, liquidation scenarios, oracle timestamp validation, and an invariant check for recorded collateral deposits.

Test results may change as the code and tests evolve. Run the commands above to verify the current checkout.

## Sepolia Deployment

The deployment script is:

```text
script/DeployStablecoin.s.sol
```

Deploy using Foundry:

```bash
forge script script/DeployStablecoin.s.sol:DeployStablecoin \
  --rpc-url "$SEPOLIA_RPC_URL" \
  --private-key "$PRIVATE_KEY" \
  --broadcast \
  --verify
```

Only deploy with a wallet you control and whose private key has never been exposed. Make sure the wallet has enough Sepolia ETH for deployment gas.

## Deployed Contracts

Network: **Ethereum Sepolia** (Chain ID: `11155111`)

| Contract | Address |
|---|---|
| DecentralizedStableCoin (DSC) | `0xb694Ec7ffCeC23c2d012d564967dC73fB02db9A0` |
| DSCEngine | `0x7157f415cbd0977dbA10593599a18e6E9A5c1Aa5` |

View the deployed DSC contract on [Sepolia Etherscan](https://sepolia.etherscan.io/address/0xb694ec7ffcec23c2d012d564967dc73fb02db9a0).

The addresses above refer to the recorded deployment. Confirm the active deployment and constructor configuration before interacting with the contracts.

## Security Considerations

- The engine checks user health factors before allowing debt-increasing or collateral-withdrawing operations.
- Liquidation is restricted to positions below the minimum health factor.
- Oracle data is checked for freshness and timestamp validity.
- Token transfers and state changes are protected by Solidity transaction atomicity; failed calls revert the transaction.
- The protocol depends on supported collateral tokens and external Chainlink price feeds behaving as expected.

**Important:** Passing tests and deploying to a testnet do not prove that a smart contract is secure. This code has not been independently audited. Do not use real funds or deploy to mainnet without a thorough security review and audit.

## Limitations

- The current deployment targets Sepolia testnet.
- The protocol supports only the collateral tokens configured at deployment.
- Oracle timeout and liquidation parameters are code-level configuration and may need network-specific review.
- This is an educational implementation, not a production-ready stablecoin system.

## License

This project is released under the MIT License.
