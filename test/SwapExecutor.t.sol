// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import "forge-std/Test.sol";
import "../src/SwapExecutor.sol";
import "./mocks/MockUniswapRouter.sol";

contract SwapExecutorTest is Test {
    SwapExecutor public executor;
    MockUniswapRouter public router;
    MockERC20 public usdc;
    MockERC20 public weth;

    address public alice = makeAddr("alice");
    address public bob   = makeAddr("bob");

    uint256 constant ONE_ETH      = 1 ether;
    uint256 constant MIN_USDC_OUT = 1900e6;

    function setUp() public {
        weth = new MockERC20("Wrapped Ether", "WETH", 18);
        usdc = new MockERC20("USD Coin", "USDC", 6);

        router   = new MockUniswapRouter(address(weth), address(usdc));
        executor = new SwapExecutor(address(router), address(usdc));

        usdc.setMinter(address(router));

        vm.deal(alice, 10 ether);
        vm.deal(bob,   10 ether);
    }

    function test_createSwapRequest_success() public {
        vm.prank(alice);
        uint256 id = executor.createSwapRequest(ONE_ETH, MIN_USDC_OUT);

        assertEq(id, 0);

        (
            uint256 storedId,
            address requester,
            uint256 ethAmount,
            uint256 minUsdc,
            uint256 usdcReceived,
            ,
            uint256 executedAt,
            SwapExecutor.SwapStatus status
        ) = executor.swapRequests(id);

        assertEq(storedId,     0);
        assertEq(requester,    alice);
        assertEq(ethAmount,    ONE_ETH);
        assertEq(minUsdc,      MIN_USDC_OUT);
        assertEq(usdcReceived, 0);
        assertEq(executedAt,   0);
        assertEq(uint8(status), uint8(SwapExecutor.SwapStatus.Pending));
    }

    function test_createSwapRequest_revertsOnZeroEth() public {
        vm.prank(alice);
        vm.expectRevert(SwapExecutor.ZeroEthAmount.selector);
        executor.createSwapRequest(0, MIN_USDC_OUT);
    }

    function test_createSwapRequest_revertsOnZeroMinUsdc() public {
        vm.prank(alice);
        vm.expectRevert(SwapExecutor.ZeroMinUsdcOut.selector);
        executor.createSwapRequest(ONE_ETH, 0);
    }

    function test_executeSwap_success() public {
        vm.prank(alice);
        uint256 id = executor.createSwapRequest(ONE_ETH, MIN_USDC_OUT);

        vm.prank(alice);
        executor.executeSwap{value: ONE_ETH}(id);

        assertEq(usdc.balanceOf(alice), 2000e6);

        (,,,,uint256 usdcReceived,,uint256 executedAt, SwapExecutor.SwapStatus status)
            = executor.swapRequests(id);

        assertEq(usdcReceived, 2000e6);
        assertGt(executedAt, 0);
        assertEq(uint8(status), uint8(SwapExecutor.SwapStatus.Executed));
    }

    function test_executeSwap_revertsWrongEthAmount() public {
        vm.prank(alice);
        uint256 id = executor.createSwapRequest(ONE_ETH, MIN_USDC_OUT);

        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(
                SwapExecutor.InsufficientEthSent.selector,
                ONE_ETH,
                0.5 ether
            )
        );
        executor.executeSwap{value: 0.5 ether}(id);
    }

    function test_executeSwap_revertsIfNotRequester() public {
        vm.prank(alice);
        uint256 id = executor.createSwapRequest(ONE_ETH, MIN_USDC_OUT);

        vm.prank(bob);
        vm.expectRevert(
            abi.encodeWithSelector(SwapExecutor.NotRequester.selector, id, bob)
        );
        executor.executeSwap{value: ONE_ETH}(id);
    }

    function test_executeSwap_revertsIfAlreadyExecuted() public {
        vm.prank(alice);
        uint256 id = executor.createSwapRequest(ONE_ETH, MIN_USDC_OUT);

        vm.prank(alice);
        executor.executeSwap{value: ONE_ETH}(id);

        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(
                SwapExecutor.RequestNotPending.selector,
                id,
                SwapExecutor.SwapStatus.Executed
            )
        );
        executor.executeSwap{value: ONE_ETH}(id);
    }
    function test_executeSwap_revertsIfSwapFails() public {
        router.setShouldFail(true);

        vm.prank(alice);
        uint256 id = executor.createSwapRequest(ONE_ETH, MIN_USDC_OUT);

        vm.prank(alice);
        vm.expectRevert(SwapExecutor.SwapFailed.selector);
        executor.executeSwap{value: ONE_ETH}(id);
    }

    function test_cancelSwapRequest_success() public {
        vm.prank(alice);
        uint256 id = executor.createSwapRequest(ONE_ETH, MIN_USDC_OUT);

        vm.prank(alice);
        executor.cancelSwapRequest(id);

        (,,,,,,,SwapExecutor.SwapStatus status) = executor.swapRequests(id);
        assertEq(uint8(status), uint8(SwapExecutor.SwapStatus.Cancelled));
    }

    function test_cancelSwapRequest_revertsIfNotOwner() public {
        vm.prank(alice);
        uint256 id = executor.createSwapRequest(ONE_ETH, MIN_USDC_OUT);

        vm.prank(bob);
        vm.expectRevert(
            abi.encodeWithSelector(SwapExecutor.NotRequester.selector, id, bob)
        );
        executor.cancelSwapRequest(id);
    }

    function test_getUserSwapHistory() public {
        vm.startPrank(alice);
        uint256 id0 = executor.createSwapRequest(ONE_ETH, MIN_USDC_OUT);
        executor.createSwapRequest(2 ether, MIN_USDC_OUT);
        executor.executeSwap{value: ONE_ETH}(id0);
        vm.stopPrank();

        SwapExecutor.SwapRequest[] memory history = executor.getUserSwapHistory(alice);
        assertEq(history.length, 2);
        assertEq(uint8(history[0].status), uint8(SwapExecutor.SwapStatus.Executed));
        assertEq(uint8(history[1].status), uint8(SwapExecutor.SwapStatus.Pending));
    }

    function testFuzz_createAndExecute(uint96 ethAmount) public {
        vm.assume(ethAmount > 0.001 ether && ethAmount <= 5 ether);
        vm.deal(alice, uint256(ethAmount) + 1 ether);

        uint256 expectedUsdc = (uint256(ethAmount) * 2000e6) / 1 ether;
        uint256 minOut = expectedUsdc * 95 / 100;

        vm.prank(alice);
        uint256 id = executor.createSwapRequest(ethAmount, minOut);

        vm.prank(alice);
        executor.executeSwap{value: ethAmount}(id);

        assertEq(usdc.balanceOf(alice), expectedUsdc);
    }
}