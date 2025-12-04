// SPDX-License-Identifier: BUSL-1.1
pragma solidity ^0.8.0;

import "./SpokePool.sol";
import "./external/interfaces/ISnowbridgeGateway.sol";

/**
 * @notice SpokePool implementation for Snowbridge-connected chains (e.g. a DOT-native EVM chain).
 * @dev Uses the Snowbridge Gateway V2 contract to return funds to the HubPool once bundles are executed.
 */
contract Snowbridge_SpokePool is SpokePool {
    // Snowbridge Gateway entrypoint on this chain.
    ISnowbridgeGateway public gateway;

    // Raw SCALE-encoded XCM bytes that instruct AssetHub/BridgeHub to forward funds to the HubPool.
    bytes public hubPoolXcm;

    // SCALE-encoded claimer address for trapped assets on AssetHub.
    bytes public hubPoolClaimer;

    // Fees (in native token) forwarded alongside `v2_sendMessage`.
    uint128 public executionFee;
    uint128 public relayerFee;

    event SetGateway(address indexed newGateway, address indexed oldGateway);
    event SetHubPoolXcm(bytes hubPoolXcm);
    event SetHubPoolClaimer(bytes hubPoolClaimer);
    event SetFees(uint128 executionFee, uint128 relayerFee);

    error GatewayNotSet();
    error TokenNotRegistered();
    error AmountExceedsUint128();
    error NotCrossDomainAdmin();

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor(
        address _wrappedNativeTokenAddress,
        uint32 _depositQuoteTimeBuffer,
        uint32 _fillDeadlineBuffer
    )
        SpokePool(
            _wrappedNativeTokenAddress,
            _depositQuoteTimeBuffer,
            _fillDeadlineBuffer,
            // Snowbridge SpokePool does not use OFT messaging; setting destination eid and fee cap to 0.
            0,
            0
        )
    {} // solhint-disable-line no-empty-blocks

    /**
     * @notice Initialize the Snowbridge spoke.
     * @param _gateway Snowbridge Gateway V2 contract.
     * @param _initialDepositId Starting deposit ID.
     * @param _crossDomainAdmin Admin address.
     * @param _withdrawalRecipient HubPool address on Ethereum to receive bridged funds.
     * @param _hubPoolXcm SCALE-encoded VersionedXcm payload that unlocks/forwards assets to the HubPool.
     * @param _hubPoolClaimer SCALE-encoded claimer address for trapped assets on AssetHub.
     * @param _executionFee XCM execution fee (in native token) to forward with `v2_sendMessage`.
     * @param _relayerFee Relayer incentive (in native token) to forward with `v2_sendMessage`.
     */
    function initialize(
        ISnowbridgeGateway _gateway,
        uint32 _initialDepositId,
        address _crossDomainAdmin,
        address _withdrawalRecipient,
        bytes calldata _hubPoolXcm,
        bytes calldata _hubPoolClaimer,
        uint128 _executionFee,
        uint128 _relayerFee
    ) public initializer {
        __SpokePool_init(_initialDepositId, _crossDomainAdmin, _withdrawalRecipient);
        _setGateway(_gateway);
        _setHubPoolXcm(_hubPoolXcm);
        _setHubPoolClaimer(_hubPoolClaimer);
        _setFees(_executionFee, _relayerFee);
    }

    /**
     * @notice Update Gateway address.
     */
    function setGateway(ISnowbridgeGateway _gateway) external onlyAdmin {
        _setGateway(_gateway);
    }

    /**
     * @notice Update XCM payload used when bridging funds back to the HubPool.
     */
    function setHubPoolXcm(bytes calldata _hubPoolXcm) external onlyAdmin {
        _setHubPoolXcm(_hubPoolXcm);
    }

    /**
     * @notice Update claimer location for trapped assets on AssetHub.
     */
    function setHubPoolClaimer(bytes calldata _hubPoolClaimer) external onlyAdmin {
        _setHubPoolClaimer(_hubPoolClaimer);
    }

    /**
     * @notice Update execution and relayer fees (in native token).
     */
    function setFees(uint128 _executionFee, uint128 _relayerFee) external onlyAdmin {
        _setFees(_executionFee, _relayerFee);
    }

    /**************************************
     *        INTERNAL FUNCTIONS          *
     **************************************/

    /**
     * @notice Bridge tokens back to the HubPool using Snowbridge Gateway V2.
     * @dev Expects the token to be registered with the Gateway and the contract to hold enough native
     *      balance to cover `executionFee + relayerFee`.
     */
    function _bridgeTokensToHubPool(uint256 amountToReturn, address l2TokenAddress) internal override {
        if (address(gateway) == address(0)) revert GatewayNotSet();
        if (!gateway.isTokenRegistered(l2TokenAddress)) revert TokenNotRegistered();
        if (amountToReturn > type(uint128).max) revert AmountExceedsUint128();

        // Single asset: ERC20 native token registered with Snowbridge.
        bytes[] memory assets = new bytes[](1);
        assets[0] = abi.encode(uint8(0), l2TokenAddress, uint128(amountToReturn));

        gateway.v2_sendMessage{ value: executionFee + relayerFee }(
            hubPoolXcm,
            assets,
            hubPoolClaimer,
            executionFee,
            relayerFee
        );
    }

    // Check that admin calls originate from the configured cross domain admin.
    function _requireAdminSender() internal view override {
        if (msg.sender != crossDomainAdmin) revert NotCrossDomainAdmin();
    }

    function _setGateway(ISnowbridgeGateway _gateway) internal {
        address oldGateway = address(gateway);
        gateway = _gateway;
        emit SetGateway(address(_gateway), oldGateway);
    }

    function _setHubPoolXcm(bytes calldata _hubPoolXcm) internal {
        hubPoolXcm = _hubPoolXcm;
        emit SetHubPoolXcm(_hubPoolXcm);
    }

    function _setHubPoolClaimer(bytes calldata _hubPoolClaimer) internal {
        hubPoolClaimer = _hubPoolClaimer;
        emit SetHubPoolClaimer(_hubPoolClaimer);
    }

    function _setFees(uint128 _executionFee, uint128 _relayerFee) internal {
        executionFee = _executionFee;
        relayerFee = _relayerFee;
        emit SetFees(_executionFee, _relayerFee);
    }
}
