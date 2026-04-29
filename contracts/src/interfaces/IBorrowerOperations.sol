// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

/// @notice Mezo BorrowerOperations surface used by Helm.
/// @dev    `repayMUSDFor` and `addCollFor` are the Helm-path methods. On mainnet they are
///         satisfied by `BorrowerOperationsSignatures` (EIP-712-delegated adjustTrove) — see
///         architecture.md §11. The mock in `test/mocks` implements them directly so the full
///         loop can be tested deterministically.
interface IBorrowerOperations {
    function addColl(address _upperHint, address _lowerHint) external payable;

    function adjustTrove(
        uint256 _maxFeePercentage,
        uint256 _collWithdrawal,
        uint256 _debtChange,
        bool _isDebtIncrease,
        address _upperHint,
        address _lowerHint
    ) external payable;

    function repayMUSD(uint256 _amount, address _upperHint, address _lowerHint) external;

    function closeTrove() external;

    function withdrawMUSD(uint256 _maxFeePercentage, uint256 _amount, address _upperHint, address _lowerHint)
        external;

    function repayMUSDFor(address _borrower, uint256 _amount, address _upperHint, address _lowerHint) external;

    function addCollFor(address _borrower, address _upperHint, address _lowerHint) external payable;
}
