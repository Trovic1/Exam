// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import "forge-std/Script.sol";
import "../src/SwapExecutor.sol";

contract InteractSwapExecutor is Script {
    address constant UNISWAP_V2_ROUTER = 0x7a250d5630B4cF539739dF2C5dAcb4c659F2488D;
    address constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48; // mainnet USDC

    function run() external {
        uint256 userKey = vm.envUint("PRIVATE_KEY");
        address user = vm.addr(userKey);

        vm.startBroadcast(userKey);

        SwapExecutor executor = new SwapExecutor(UNISWAP_V2_ROUTER, USDC);
        console2.log("SwapExecutor deployed at:", address(executor));

        uint256 requestId = executor.createSwapRequest(0.01 ether, 1e6);
        console2.log("Created request ID:", requestId);

        executor.executeSwap{value: 0.01 ether}(requestId);
        console2.log("Swap executed!");

        vm.stopBroadcast();

        (bool ok, bytes memory data) = USDC.staticcall(
            abi.encodeWithSignature("balanceOf(address)", user)
        );
        if (ok) {
            uint256 bal = abi.decode(data, (uint256));
            console2.log("USDC balance after swap:", bal);
        }
    }
}