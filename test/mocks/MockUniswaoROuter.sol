// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import "../../src/interfaces/IUniswapV2Router.sol";

contract MockUniswapRouter is IUniswapV2Router02 {
    address private immutable _weth;
    address private immutable _usdc;

    uint256 public constant RATE = 2000e6;
    bool public shouldFail;

    constructor(address weth_, address usdc_) {
        _weth = weth_;
        _usdc = usdc_;
    }

    function setShouldFail(bool _fail) external {
        shouldFail = _fail;
    }

    function WETH() external view override returns (address) {
        return _weth;
    }

    function swapExactETHForTokens(
        uint256 amountOutMin,
        address[] calldata path,
        address to,
        uint256
    ) external payable override returns (uint256[] memory amounts) {
        require(!shouldFail, "MockRouter: swap failed");
        require(path.length == 2, "MockRouter: bad path");

        uint256 usdcOut = (msg.value * RATE) / 1 ether;
        require(usdcOut >= amountOutMin, "MockRouter: insufficient output");

        MockERC20(_usdc).mint(to, usdcOut);

        amounts = new uint256[](2);
        amounts[0] = msg.value;
        amounts[1] = usdcOut;
    }

    function getAmountsOut(
        uint256 amountIn,
        address[] calldata
    ) external pure override returns (uint256[] memory amounts) {
        amounts = new uint256[](2);
        amounts[0] = amountIn;
        amounts[1] = (amountIn * RATE) / 1 ether;
    }
}

contract MockERC20 {
    string public name;
    string public symbol;
    uint8 public decimals;
    uint256 public totalSupply;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    address public minter;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    constructor(string memory _name, string memory _symbol, uint8 _decimals) {
        name = _name;
        symbol = _symbol;
        decimals = _decimals;
        minter = msg.sender;
    }

    function setMinter(address _minter) external {
        minter = _minter;
    }

    function mint(address to, uint256 amount) external {
        require(msg.sender == minter, "MockERC20: not minter");
        balanceOf[to] += amount;
        totalSupply += amount;
        emit Transfer(address(0), to, amount);
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        require(balanceOf[msg.sender] >= amount, "MockERC20: insufficient");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        emit Transfer(msg.sender, to, amount);
        return true;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        require(balanceOf[from] >= amount, "MockERC20: insufficient");
        require(allowance[from][msg.sender] >= amount, "MockERC20: allowance");
        allowance[from][msg.sender] -= amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
        return true;
    }
}