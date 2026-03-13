// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import "forge-std/Script.sol";
import "../src/SwapExecutor.sol";

contract DeploySwapExecutor is Script {
    address constant UNISWAP_V2_ROUTER = 0x7a250d5630B4cF539739dF2C5dAcb4c659F2488D;
    address constant USDC_SEPOLIA      = 0x1c7D4B196Cb0C7B01d743Fbc6116a902379C7238;

    function run() external returns (SwapExecutor executor) {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");

        vm.startBroadcast(deployerKey);
        executor = new SwapExecutor(UNISWAP_V2_ROUTER, USDC_SEPOLIA);
        vm.stopBroadcast();

        console2.log("SwapExecutor deployed at:", address(executor));
    }
}