// SPDX-License-Identifier: BUSL-1.1
pragma solidity ^0.8.0;

import "./interfaces/AdapterInterface.sol";
import "../external/interfaces/ISnowbridgeGateway.sol";

/**
 * @notice L1 adapter that uses Snowbridge Gateway V2 to deliver messages and tokens to a Snowbridge SpokePool.
 * @dev This contract is intended to be delegatecalled by the HubPool.
 * @dev The XCM payloads produced here are simple wrappers around the target + call data (and token recipient),
 *      assuming a downstream XCM handler/forwarder on the Snowbridge side will decode and dispatch them.
 *      Update `_encodeForwardCall` / `_encodeForwardTokens` if the destination expects a different format.
 */
// solhint-disable-next-line contract-name-camelcase
contract Snowbridge_Adapter is AdapterInterface {
    ISnowbridgeGateway public immutable GATEWAY;

    // SCALE-encoded claimer address for trapped assets on AssetHub.
    bytes public immutable CLAIMER;

    // Native token fees forwarded with v2_sendMessage.
    uint128 public immutable EXECUTION_FEE;
    uint128 public immutable RELAYER_FEE;

    error InsufficientNativeForFees();

    constructor(ISnowbridgeGateway _gateway, bytes memory _claimer, uint128 _executionFee, uint128 _relayerFee) {
        GATEWAY = _gateway;
        CLAIMER = _claimer;
        EXECUTION_FEE = _executionFee;
        RELAYER_FEE = _relayerFee;
    }

    /**
     * @notice Relay an arbitrary message to the destination SpokePool using Snowbridge Gateway.
     * @dev Encodes the target + calldata into an XCM payload expected to be unwrapped by a destination forwarder.
     */
    function relayMessage(address target, bytes calldata message) external payable override {
        bytes memory xcm = _encodeForwardCall(target, message);
        _sendToGateway(xcm, new bytes[](0));
        emit MessageRelayed(target, message);
    }

    /**
     * @notice Bridge tokens to the destination SpokePool.
     * @dev Uses Snowbridge ERC20 asset encoding. Amount must fit in uint128 per Gateway requirements.
     */
    function relayTokens(
        address l1Token,
        address, // l2Token unused for Snowbridge; token mapping is handled by Gateway registration.
        uint256 amount,
        address to
    ) external payable override {
        require(amount <= type(uint128).max, "Amount exceeds uint128");

        // Encode single ERC20 asset per Snowbridge ABI: abi.encode(uint8(0), token, amount).
        bytes[] memory assets = new bytes[](1);
        assets[0] = abi.encode(uint8(0), l1Token, uint128(amount));

        // XCM payload expected to forward bridged assets to `to` on the destination chain.
        bytes memory xcm = _encodeForwardTokens(to);

        _sendToGateway(xcm, assets);
        emit TokensRelayed(l1Token, address(0), amount, to);
    }

    /**
     * @dev Sends prepared XCM + assets via Snowbridge Gateway.
     */
    function _sendToGateway(bytes memory xcm, bytes[] memory assets) internal {
        uint256 fee = EXECUTION_FEE + RELAYER_FEE;
        if (address(this).balance < fee) revert InsufficientNativeForFees();
        GATEWAY.v2_sendMessage{ value: fee }(xcm, assets, CLAIMER, EXECUTION_FEE, RELAYER_FEE);
    }

    /**
     * @dev Wrap target + calldata for destination forwarder. Update to match the deployed forwarder/XCM schema.
     */
    function _encodeForwardCall(address target, bytes memory callData) internal pure returns (bytes memory) {
        return abi.encode(target, callData);
    }

    /**
     * @dev Wrap token recipient for destination forwarder. Update to match the deployed forwarder/XCM schema.
     */
    function _encodeForwardTokens(address to) internal pure returns (bytes memory) {
        return abi.encode(to);
    }
}
