// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.28;

/**
 * @notice Minimal Snowbridge Gateway V2 interface used by the Snowbridge SpokePool implementation.
 * @dev Snowbridge publishes the full interface under `@snowbridge/contracts/src/v2/IGateway.sol`.
 */
interface ISnowbridgeGateway {
    function v2_sendMessage(
        bytes calldata xcm,
        bytes[] calldata assets,
        bytes calldata claimer,
        uint128 executionFee,
        uint128 relayerFee
    ) external payable;

    function isTokenRegistered(address token) external view returns (bool);
}
