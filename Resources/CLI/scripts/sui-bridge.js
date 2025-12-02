#!/usr/bin/env node
/**
 * Sui Transaction Bridge for Notes Publisher
 *
 * This script builds and signs Sui transactions using zkLogin credentials.
 * It's called from Swift via the bundled Node.js runtime.
 *
 * Commands:
 *   build-site-tx     Build a transaction to create/update a Walrus Site
 *   sign-tx           Sign transaction bytes with zkLogin signature
 *   execute-tx        Execute a signed transaction
 *   get-site-info     Get information about an existing site
 */

import { SuiClient } from '@mysten/sui/client';
import { Transaction } from '@mysten/sui/transactions';
import { Ed25519Keypair } from '@mysten/sui/keypairs/ed25519';
import { getZkLoginSignature, genAddressSeed } from '@mysten/sui/zklogin';
import { readFileSync } from 'fs';

// Network configurations
const NETWORKS = {
  localnet: {
    rpcUrl: 'http://localhost:9000',
    walrusSitesPackage: process.env.WALRUS_SITES_PACKAGE || null,
    exchangeObjects: [],
  },
  testnet: {
    rpcUrl: 'https://fullnode.testnet.sui.io:443',
    walrusSitesPackage: '0xf99aee9f21493e1590e7e5a9aea6f343a1f381031a04a732724871fc294be799',
    // WAL exchange pool objects from Walrus testnet config
    exchangeObjects: [
      '0xf4d164ea2def5fe07dc573992a029e010dba09b1a8dcbc44c5c2e79567f39073',
      '0x19825121c52080bb1073662231cfea5c0e4d905fd13e95f21e9a018f2ef41862',
      '0x83b454e524c71f30803f4d6c302a86fb6a39e96cdfb873c2d1e93bc1c26a3bc5',
      '0x8d63209cf8589ce7aef8f262437163c67577ed09f3e636a9d8e0813843fb8bf1',
    ],
  },
  mainnet: {
    rpcUrl: 'https://fullnode.mainnet.sui.io:443',
    walrusSitesPackage: '0x26eb7ee8688da02c5f671679524e379f0b837a12f1d1d799f255b7eea260ad27',
    exchangeObjects: [], // No exchange on mainnet - buy WAL on DEX
  }
};

/**
 * Create an Ed25519 keypair from raw private key bytes
 */
function keypairFromPrivateKey(privateKeyBase64) {
  const privateKeyBytes = Buffer.from(privateKeyBase64, 'base64');
  return Ed25519Keypair.fromSecretKey(privateKeyBytes);
}

/**
 * Resolve network config and package id (allow override via params/env)
 */
function resolveConfig(network, overridePackageId) {
  const config = NETWORKS[network];
  if (!config) {
    throw new Error(`Unsupported network: ${network}`);
  }

  const walrusSitesPackage =
    overridePackageId || config.walrusSitesPackage || process.env.WALRUS_SITES_PACKAGE;

  if (!walrusSitesPackage) {
    throw new Error(`Walrus Sites package ID required for network ${network}`);
  }

  return {
    ...config,
    walrusSitesPackage,
  };
}

/**
 * Convert Walrus blob ID (base36 or hex) into BigInt for Move u256
 */
function blobIdToBigInt(blobId) {
  if (!blobId) throw new Error('Missing blobId');
  const trimmed = blobId.trim();

  if (trimmed.startsWith('0x')) {
    return BigInt(trimmed);
  }

  const alphabet = '0123456789abcdefghijklmnopqrstuvwxyz';
  let value = 0n;
  for (const ch of trimmed.toLowerCase()) {
    const idx = alphabet.indexOf(ch);
    if (idx === -1) {
      throw new Error(`Invalid blobId character: ${ch}`);
    }
    value = value * 36n + BigInt(idx);
  }
  return value;
}

/**
 * Build a transaction to create a new Walrus Site
 */
async function buildCreateSiteTx(params) {
  const { network, senderAddress, siteName, resources, walrusPackageId } = params;
  const config = resolveConfig(network, walrusPackageId);
  const client = new SuiClient({ url: config.rpcUrl });

  const tx = new Transaction();
  tx.setSender(senderAddress);

  // Create the site object
  // Note: The exact function signature depends on the Walrus Sites contract
  // This is a placeholder - need to verify actual Move function
  const site = tx.moveCall({
    target: `${config.walrusSitesPackage}::site::new`,
    arguments: [
      tx.pure.string(siteName),
    ],
  });

  // Attach resources (path -> blobId) to the new site
  if (Array.isArray(resources)) {
    for (const resource of resources) {
      const blobBigInt = blobIdToBigInt(resource.blobId);
      tx.moveCall({
        target: `${config.walrusSitesPackage}::site::add_resource`,
        arguments: [
          site,
          tx.pure.string(resource.path),
          tx.pure.u256(blobBigInt),
        ],
      });
    }
  }

  // Build the transaction bytes
  const bytes = await tx.build({ client });

  return {
    txBytes: Buffer.from(bytes).toString('base64'),
    digest: '', // Will be computed during signing
  };
}

/**
 * Sign transaction bytes with zkLogin signature
 */
async function signTransaction(params) {
  const {
    txBytes,
    ephemeralPrivateKey,  // Base64 encoded
    zkProof,              // Object from Enoki API
    maxEpoch,
    userSalt,
    jwt,                  // For address seed computation
  } = params;

  // Decode JWT to get claims
  const jwtParts = jwt.split('.');
  const payload = JSON.parse(Buffer.from(jwtParts[1], 'base64').toString());

  // Create ephemeral keypair from private key
  const keypair = keypairFromPrivateKey(ephemeralPrivateKey);

  // Sign with ephemeral key
  const txBytesBuffer = Buffer.from(txBytes, 'base64');
  const { signature: ephemeralSignature } = await keypair.signTransaction(txBytesBuffer);

  // Compute address seed
  const addressSeed = genAddressSeed(
    BigInt(userSalt),
    'sub',
    payload.sub,
    payload.aud
  ).toString();

  // Create zkLogin signature
  const zkLoginSignature = getZkLoginSignature({
    inputs: {
      ...zkProof,
      addressSeed,
    },
    maxEpoch,
    userSignature: ephemeralSignature,
  });

  return {
    signature: zkLoginSignature,
    txBytes: txBytes,
  };
}

/**
 * Execute a signed transaction
 */
async function executeTransaction(params) {
  const { network, txBytes, signature } = params;
  const config = NETWORKS[network];
  const client = new SuiClient({ url: config.rpcUrl });

  const result = await client.executeTransactionBlock({
    transactionBlock: txBytes,
    signature: signature,
    options: {
      showInput: true,
      showEvents: true,
      showEffects: true,
      showObjectChanges: true,
    },
  });

  return {
    digest: result.digest,
    status: result.effects?.status?.status,
    createdObjects: result.objectChanges?.filter(c => c.type === 'created') || [],
    errors: result.effects?.status?.error,
  };
}

/**
 * Get information about an existing site
 */
async function getSiteInfo(params) {
  const { network, siteObjectId } = params;
  const config = NETWORKS[network];
  const client = new SuiClient({ url: config.rpcUrl });

  const object = await client.getObject({
    id: siteObjectId,
    options: {
      showContent: true,
      showOwner: true,
    },
  });

  return {
    objectId: siteObjectId,
    owner: object.data?.owner,
    content: object.data?.content,
  };
}

/**
 * Build transaction to add/update resources on a site
 */
async function buildUpdateSiteTx(params) {
  const { network, senderAddress, siteObjectId, resources, walrusPackageId } = params;
  const config = resolveConfig(network, walrusPackageId);
  const client = new SuiClient({ url: config.rpcUrl });

  const tx = new Transaction();
  tx.setSender(senderAddress);

  // Get the site object
  const siteObject = tx.object(siteObjectId);

  // Add resources (path -> blobId mappings)
  for (const resource of resources) {
    const blobBigInt = blobIdToBigInt(resource.blobId);
    tx.moveCall({
      target: `${config.walrusSitesPackage}::site::add_resource`,
      arguments: [
        siteObject,
        tx.pure.string(resource.path),
        tx.pure.u256(blobBigInt),
      ],
    });
  }

  const bytes = await tx.build({ client });

  return {
    txBytes: Buffer.from(bytes).toString('base64'),
  };
}

/**
 * Get current epoch from the network
 */
async function getCurrentEpoch(params) {
  const { network } = params;
  const config = NETWORKS[network];
  const client = new SuiClient({ url: config.rpcUrl });

  const state = await client.getLatestSuiSystemState();

  return {
    epoch: parseInt(state.epoch),
    epochStartTimestamp: state.epochStartTimestampMs,
  };
}

/**
 * Build a transaction to swap SUI for WAL using Walrus exchange pool
 * This uses the fixed-rate exchange contract from Walrus testnet
 */
async function buildSwapTx(params) {
  const { network, senderAddress, amountMist, exchangeObjectId } = params;
  const config = NETWORKS[network];
  const client = new SuiClient({ url: config.rpcUrl });

  // Get exchange object ID - use provided or pick random from config
  let exchangeId = exchangeObjectId;
  if (!exchangeId) {
    const exchanges = config.exchangeObjects;
    if (!exchanges || exchanges.length === 0) {
      throw new Error(`No exchange objects configured for network ${network}. Swap is only available on testnet.`);
    }
    exchangeId = exchanges[Math.floor(Math.random() * exchanges.length)];
  }

  // Fetch the exchange object to get its package ID
  const exchangeObject = await client.getObject({
    id: exchangeId,
    options: { showType: true, showContent: true },
  });

  if (!exchangeObject.data) {
    throw new Error(`Exchange object ${exchangeId} not found`);
  }

  // Extract package ID from object type (e.g., "0x...::wal_exchange::Exchange")
  const objectType = exchangeObject.data.type;
  const packageId = objectType.split('::')[0];

  // Get the exchange rate for estimation
  let estimatedWal = 0n;
  if (exchangeObject.data.content?.fields?.rate) {
    const rate = exchangeObject.data.content.fields.rate.fields;
    const walRate = BigInt(rate.wal);
    const suiRate = BigInt(rate.sui);
    estimatedWal = (BigInt(amountMist) * walRate) / suiRate;
  }

  // Build the transaction
  const tx = new Transaction();
  tx.setSender(senderAddress);

  // Split the amount from gas coin
  const [splitCoin] = tx.splitCoins(tx.gas, [tx.pure.u64(amountMist)]);

  // Call exchange_all_for_wal on the exchange contract
  // Function signature: exchange_all_for_wal(exchange: &mut Exchange, sui: Coin<SUI>): Coin<WAL>
  const walCoin = tx.moveCall({
    target: `${packageId}::wal_exchange::exchange_all_for_wal`,
    arguments: [
      tx.object(exchangeId),  // &mut Exchange
      splitCoin,               // Coin<SUI>
    ],
  });

  // Transfer the WAL coin to the sender
  tx.transferObjects([walCoin], tx.pure.address(senderAddress));

  // Build the transaction bytes
  const bytes = await tx.build({ client });

  return {
    txBytes: Buffer.from(bytes).toString('base64'),
    exchangeId: exchangeId,
    amountMist: amountMist,
    estimatedWalFrost: estimatedWal.toString(),
  };
}

// Main CLI handler
async function main() {
  const args = process.argv.slice(2);
  const command = args[0];

  if (!command || command === '--help') {
    console.log(`
Sui Transaction Bridge for Notes Publisher

Usage: sui-bridge.js <command> [options]

Commands:
  build-site-tx     Build a transaction to create a new site
  build-update-tx   Build a transaction to update site resources
  build-swap-tx     Build a transaction to swap SUI for WAL (testnet only)
  sign-tx           Sign transaction bytes with zkLogin
  execute-tx        Execute a signed transaction
  get-site-info     Get information about an existing site
  get-epoch         Get current epoch from network

Options are passed as JSON via stdin.

Example:
  echo '{"network":"testnet","senderAddress":"0x..."}' | node sui-bridge.js get-epoch
    `);
    process.exit(0);
  }

  // Check for --params argument first (preferred, avoids stdin blocking)
  let params = {};
  const paramsIndex = args.indexOf('--params');
  if (paramsIndex !== -1 && args[paramsIndex + 1]) {
    params = JSON.parse(args[paramsIndex + 1]);
  } else {
    // Fall back to stdin only if --params not provided
    try {
      const input = readFileSync(0, 'utf-8');
      if (input.trim()) {
        params = JSON.parse(input);
      }
    } catch (e) {
      // No stdin input or invalid JSON
    }
  }

  try {
    let result;

    switch (command) {
      case 'build-site-tx':
        result = await buildCreateSiteTx(params);
        break;
      case 'build-update-tx':
        result = await buildUpdateSiteTx(params);
        break;
      case 'build-swap-tx':
        result = await buildSwapTx(params);
        break;
      case 'sign-tx':
        result = await signTransaction(params);
        break;
      case 'execute-tx':
        result = await executeTransaction(params);
        break;
      case 'get-site-info':
        result = await getSiteInfo(params);
        break;
      case 'get-epoch':
        result = await getCurrentEpoch(params);
        break;
      default:
        console.error(`Unknown command: ${command}`);
        process.exit(1);
    }

    // Output result as JSON
    console.log(JSON.stringify(result, null, 2));
  } catch (error) {
    console.error(JSON.stringify({
      error: true,
      message: error.message,
      stack: error.stack,
    }));
    process.exit(1);
  }
}

main();
