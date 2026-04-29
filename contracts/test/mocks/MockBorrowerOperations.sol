// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IBorrowerOperations} from "../../src/interfaces/IBorrowerOperations.sol";
import {MockTroveManager} from "./MockTroveManager.sol";
import {MockMUSD} from "./MockMUSD.sol";

/// @notice Implements just enough of BorrowerOperations for Helm's repay-on-behalf path.
///         Real Mezo mainnet integration routes the same call through BorrowerOperationsSignatures.
contract MockBorrowerOperations is IBorrowerOperations {
    MockTroveManager public immutable troveManager;
    MockMUSD public immutable musd;

    constructor(MockTroveManager _tm, MockMUSD _musd) {
        troveManager = _tm;
        musd = _musd;
    }

    function addColl(address, address) external payable override {
        troveManager.increaseColl(msg.sender, msg.value);
    }

    function addCollFor(address borrower, address, address) external payable override {
        troveManager.increaseColl(borrower, msg.value);
    }

    function adjustTrove(uint256, uint256 collWithdrawal, uint256 debtChange, bool isDebtIncrease, address, address)
        external
        payable
        override
    {
        if (msg.value > 0) troveManager.increaseColl(msg.sender, msg.value);
        if (collWithdrawal > 0) {
            troveManager.decreaseColl(msg.sender, collWithdrawal);
            payable(msg.sender).transfer(collWithdrawal);
        }
        if (debtChange > 0) {
            if (isDebtIncrease) {
                troveManager.increaseDebt(msg.sender, debtChange);
                musd.mint(msg.sender, debtChange);
            } else {
                _repay(msg.sender, msg.sender, debtChange);
            }
        }
    }

    function repayMUSD(uint256 amount, address, address) external override {
        _repay(msg.sender, msg.sender, amount);
    }

    function repayMUSDFor(address borrower, uint256 amount, address, address) external override {
        _repay(msg.sender, borrower, amount);
    }

    function withdrawMUSD(uint256, uint256 amount, address, address) external override {
        troveManager.increaseDebt(msg.sender, amount);
        musd.mint(msg.sender, amount);
    }

    function closeTrove() external override {
        uint256 debt = troveManager.getTroveDebt(msg.sender);
        if (debt > 0) _repay(msg.sender, msg.sender, debt);
        uint256 coll = troveManager.getTroveColl(msg.sender);
        if (coll > 0) {
            troveManager.decreaseColl(msg.sender, coll);
            payable(msg.sender).transfer(coll);
        }
    }

    function _repay(address payer, address borrower, uint256 amount) internal {
        uint256 debt = troveManager.getTroveDebt(borrower);
        uint256 actual = amount > debt ? debt : amount;
        musd.burn(payer, actual);
        troveManager.decreaseDebt(borrower, actual);
    }
}
