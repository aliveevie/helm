// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {IERC4626Like} from "../../src/adapters/MUSDSavingsVaultAdapter.sol";

/// @notice A shrinkable ERC-4626-like vault used to exercise venue-health and loss paths.
contract MockSavingsVault is ERC20, IERC4626Like {
    using SafeERC20 for IERC20;

    IERC20 public immutable musd;

    constructor(IERC20 _musd) ERC20("Mock MUSD Savings", "mMSV") {
        musd = _musd;
    }

    function asset() external view override returns (address) {
        return address(musd);
    }

    function totalAssets() public view override returns (uint256) {
        return musd.balanceOf(address(this));
    }

    function totalSupply() public view override(ERC20, IERC4626Like) returns (uint256) {
        return ERC20.totalSupply();
    }

    function convertToShares(uint256 assets) public view returns (uint256) {
        uint256 supply = totalSupply();
        uint256 ta = totalAssets();
        if (supply == 0 || ta == 0) return assets;
        return (assets * supply) / ta;
    }

    function convertToAssets(uint256 shares) public view override returns (uint256) {
        uint256 supply = totalSupply();
        if (supply == 0) return 0;
        return (shares * totalAssets()) / supply;
    }

    function deposit(uint256 assets, address receiver) external override returns (uint256 shares) {
        shares = convertToShares(assets);
        if (shares == 0) shares = assets;
        IERC20(address(musd)).safeTransferFrom(msg.sender, address(this), assets);
        _mint(receiver, shares);
    }

    function redeem(uint256 shares, address receiver, address owner) external override returns (uint256 assets) {
        if (owner != msg.sender) _spendAllowance(owner, msg.sender, shares);
        assets = convertToAssets(shares);
        _burn(owner, shares);
        IERC20(address(musd)).safeTransfer(receiver, assets);
    }

    function drain(uint256 amount) external {
        IERC20(address(musd)).safeTransfer(msg.sender, amount);
    }
}
