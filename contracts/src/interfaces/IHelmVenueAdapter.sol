// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

/// @notice Adapter over a Mezo Earn venue. Shares are opaque to the executor — the executor
///         tracks per-user share balances and calls back to the adapter to value them.
interface IHelmVenueAdapter {
    function asset() external view returns (address);

    function deposit(uint256 musdAmount) external returns (uint256 shares);

    function withdraw(uint256 shares) external returns (uint256 musdOut);

    function sharesToMUSD(uint256 shares) external view returns (uint256);

    function totalShares() external view returns (uint256);

    function healthScore() external view returns (uint256);
}
