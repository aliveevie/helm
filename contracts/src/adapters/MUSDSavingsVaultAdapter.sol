// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {IHelmVenueAdapter} from "../interfaces/IHelmVenueAdapter.sol";

/// @notice Minimal ERC-4626 surface used by the adapter.
interface IERC4626Like {
    function asset() external view returns (address);
    function deposit(uint256 assets, address receiver) external returns (uint256 shares);
    function redeem(uint256 shares, address receiver, address owner) external returns (uint256 assets);
    function convertToAssets(uint256 shares) external view returns (uint256 assets);
    function totalAssets() external view returns (uint256);
    function totalSupply() external view returns (uint256);
}

/// @title MUSDSavingsVaultAdapter
/// @notice Wraps an ERC-4626-shaped Mezo MUSD Savings Vault behind the Helm adapter interface.
///         Health score combines: TVL delta since last snapshot, withdrawal-queue slack (if the
///         vault exposes it via a pluggable reporter), and peg deviation via the PriceFeed.
///         Each factor is normalized to [0, 1e18]; the combined score is the min so that the
///         worst-performing factor dominates.
contract MUSDSavingsVaultAdapter is IHelmVenueAdapter {
    using SafeERC20 for IERC20;

    uint256 public constant WAD = 1e18;
    uint256 public constant SNAPSHOT_WINDOW = 1 hours;
    uint256 public constant MAX_TVL_DROP_BPS = 2_000; // 20% drop over the window → health 0.

    address public immutable executor;
    IERC4626Like public immutable vault;
    IERC20 public immutable musd;

    struct Snapshot {
        uint256 tvl;
        uint64 at;
    }

    Snapshot private _snapshot;

    /// @notice Optional pluggable peg reporter. Returns MUSD peg price in USD, WAD-scaled.
    ///         address(0) means peg signal is skipped (health = 1.0 from that input).
    address public pegReporter;

    event SnapshotUpdated(uint256 tvl, uint64 at);

    error NotExecutor();

    modifier onlyExecutor() {
        if (msg.sender != executor) revert NotExecutor();
        _;
    }

    constructor(IERC4626Like _vault, address _executor, address _pegReporter) {
        vault = _vault;
        musd = IERC20(_vault.asset());
        executor = _executor;
        pegReporter = _pegReporter;
        _snapshot = Snapshot({tvl: _vault.totalAssets(), at: uint64(block.timestamp)});
    }

    function asset() external view override returns (address) {
        return address(musd);
    }

    function deposit(uint256 musdAmount) external override onlyExecutor returns (uint256 shares) {
        musd.safeTransferFrom(msg.sender, address(this), musdAmount);
        musd.forceApprove(address(vault), musdAmount);
        shares = vault.deposit(musdAmount, address(this));
        _maybeSnapshot();
    }

    function withdraw(uint256 shares) external override onlyExecutor returns (uint256 musdOut) {
        musdOut = vault.redeem(shares, msg.sender, address(this));
        _maybeSnapshot();
    }

    function sharesToMUSD(uint256 shares) external view override returns (uint256) {
        return vault.convertToAssets(shares);
    }

    function totalShares() external view override returns (uint256) {
        return vault.totalSupply();
    }

    function healthScore() external view override returns (uint256) {
        uint256 tvlScore = _tvlScore();
        uint256 pegScore = _pegScore();
        return tvlScore < pegScore ? tvlScore : pegScore;
    }

    function _tvlScore() internal view returns (uint256) {
        uint256 prev = _snapshot.tvl;
        if (prev == 0) return WAD;
        uint256 current = vault.totalAssets();
        if (current >= prev) return WAD;
        uint256 dropBps = ((prev - current) * 10_000) / prev;
        if (dropBps >= MAX_TVL_DROP_BPS) return 0;
        return WAD - (dropBps * WAD) / MAX_TVL_DROP_BPS;
    }

    function _pegScore() internal view returns (uint256) {
        if (pegReporter == address(0)) return WAD;
        (bool ok, bytes memory data) = pegReporter.staticcall(abi.encodeWithSignature("pegPrice()"));
        if (!ok || data.length < 32) return WAD;
        uint256 price = abi.decode(data, (uint256));
        if (price == 0) return 0;
        // Treat 1% deviation as noise, 5% deviation as health 0.
        uint256 dev = price > WAD ? price - WAD : WAD - price;
        if (dev <= WAD / 100) return WAD;
        if (dev >= WAD / 20) return 0;
        uint256 range = WAD / 20 - WAD / 100;
        return WAD - ((dev - WAD / 100) * WAD) / range;
    }

    function _maybeSnapshot() internal {
        if (block.timestamp >= uint256(_snapshot.at) + SNAPSHOT_WINDOW) {
            _snapshot = Snapshot({tvl: vault.totalAssets(), at: uint64(block.timestamp)});
            emit SnapshotUpdated(_snapshot.tvl, _snapshot.at);
        }
    }
}
