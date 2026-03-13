// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import "./interfaces/IUniswapV2Router02.sol";

contract SwapExecutor {

    enum SwapStatus {
        Pending,
        Executed,
        Cancelled
    }

    struct SwapRequest {
        uint256 id;
        address requester;
        uint256 ethAmount;
        uint256 minUsdcOut;
        uint256 usdcReceived;
        uint256 createdAt;
        uint256 executedAt;
        SwapStatus status;
    }

    IUniswapV2Router02 public immutable uniswapRouter;
    address public immutable USDC;

    uint256 private _nextId;

    mapping(uint256 => SwapRequest) public swapRequests;
    mapping(address => uint256[]) private _userRequests;

    event SwapRequested(
        uint256 indexed requestId,
        address indexed requester,
        uint256 ethAmount,
        uint256 minUsdcOut,
        uint256 timestamp
    );

    event SwapExecuted(
        uint256 indexed requestId,
        address indexed requester,
        uint256 ethAmount,
        uint256 usdcReceived,
        uint256 timestamp
    );

    event SwapCancelled(
        uint256 indexed requestId,
        address indexed requester,
        uint256 timestamp
    );

    error ZeroEthAmount();
    error ZeroMinUsdcOut();
    error RequestNotFound(uint256 requestId);
    error NotRequester(uint256 requestId, address caller);
    error RequestNotPending(uint256 requestId, SwapStatus status);
    error InsufficientEthSent(uint256 required, uint256 sent);
    error SwapFailed();

    constructor(address _router, address _usdc) {
        require(_router != address(0), "SwapExecutor: zero router address");
        require(_usdc != address(0), "SwapExecutor: zero USDC address");
        uniswapRouter = IUniswapV2Router02(_router);
        USDC = _usdc;
    }

    function createSwapRequest(
        uint256 ethAmount,
        uint256 minUsdcOut
    ) external returns (uint256 requestId) {
        if (ethAmount == 0) revert ZeroEthAmount();
        if (minUsdcOut == 0) revert ZeroMinUsdcOut();

        requestId = _nextId++;

        swapRequests[requestId] = SwapRequest({
            id: requestId,
            requester: msg.sender,
            ethAmount: ethAmount,
            minUsdcOut: minUsdcOut,
            usdcReceived: 0,
            createdAt: block.timestamp,
            executedAt: 0,
            status: SwapStatus.Pending
        });

        _userRequests[msg.sender].push(requestId);

        emit SwapRequested(
            requestId,
            msg.sender,
            ethAmount,
            minUsdcOut,
            block.timestamp
        );
    }

    function executeSwap(uint256 requestId) external payable {
        SwapRequest storage req = _getValidRequest(requestId);

        if (msg.value != req.ethAmount) {
            revert InsufficientEthSent(req.ethAmount, msg.value);
        }

        address[] memory path = new address[](2);
        path[0] = uniswapRouter.WETH();
        path[1] = USDC;

        uint256[] memory amounts;
        try uniswapRouter.swapExactETHForTokens{value: msg.value}(
            req.minUsdcOut,
            path,
            req.requester,
            block.timestamp + 300
        ) returns (uint256[] memory _amounts) {
            amounts = _amounts;
        } catch {
            revert SwapFailed();
        }

        uint256 usdcOut = amounts[amounts.length - 1];

        req.usdcReceived = usdcOut;
        req.executedAt = block.timestamp;
        req.status = SwapStatus.Executed;

        emit SwapExecuted(
            requestId,
            req.requester,
            req.ethAmount,
            usdcOut,
            block.timestamp
        );
    }

    function cancelSwapRequest(uint256 requestId) external {
        SwapRequest storage req = _getValidRequest(requestId);
        req.status = SwapStatus.Cancelled;
        emit SwapCancelled(requestId, req.requester, block.timestamp);
    }

    function getUserRequestIds(
        address user
    ) external view returns (uint256[] memory) {
        return _userRequests[user];
    }
    function getUserSwapHistory(
        address user
    ) external view returns (SwapRequest[] memory history) {
        uint256[] storage ids = _userRequests[user];
        history = new SwapRequest[](ids.length);
        for (uint256 i; i < ids.length; ++i) {
            history[i] = swapRequests[ids[i]];
        }
    }

    function getQuote(
        uint256 ethAmount
    ) external view returns (uint256 usdcOut) {
        address[] memory path = new address[](2);
        path[0] = uniswapRouter.WETH();
        path[1] = USDC;
        uint256[] memory amounts = uniswapRouter.getAmountsOut(ethAmount, path);
        usdcOut = amounts[1];
    }

    function totalRequests() external view returns (uint256) {
        return _nextId;
    }

    function _getValidRequest(
        uint256 requestId
    ) internal view returns (SwapRequest storage req) {
        if (requestId >= _nextId) revert RequestNotFound(requestId);
        req = swapRequests[requestId];
        if (req.requester != msg.sender) revert NotRequester(requestId, msg.sender);
        if (req.status != SwapStatus.Pending) revert RequestNotPending(requestId, req.status);
    }

    receive() external payable {
        revert("SwapExecutor: use executeSwap()");
    }
}