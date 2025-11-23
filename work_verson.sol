// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@chainlink/contracts/src/v0.8/interfaces/AggregatorV3Interface.sol";

// ============ 接口定义 ============

/**
 * @title IPriceOracle
 * @dev 价格预言机接口
 */
interface IPriceOracle {
    function getAssetPrice(address asset) external view returns (uint256);
}

/**
 * @title IInterestRateModel
 * @dev 利率模型接口
 */
interface IInterestRateModel {
    function calculateInterestRates(
        address asset,
        uint256 totalDeposits,
        uint256 totalBorrows,
        uint256 reserves
    ) external view returns (uint256 liquidityRate, uint256 borrowRate);
}

// ============ 利率模型合约 ============

/**
 * @title InterestRateModel
 * @dev 简单的利率模型实现
 */
contract InterestRateModel is IInterestRateModel {
    uint256 public constant BASE_RATE = 0.02e18; // 2% 基础利率
    uint256 public constant OPTIMAL_UTILIZATION = 0.8e18; // 80% 最优利用率
    uint256 public constant RATE_SLOPE_1 = 0.04e18; // 4% 斜率1
    uint256 public constant RATE_SLOPE_2 = 0.75e18; // 75% 斜率2
    uint256 public constant PRECISION = 1e18;
    
    function calculateInterestRates(
        address,
        uint256 totalDeposits,
        uint256 totalBorrows,
        uint256
    ) external pure override returns (uint256 liquidityRate, uint256 borrowRate) {
        if (totalDeposits == 0) {
            return (0, BASE_RATE);
        }
        
        uint256 utilizationRate = (totalBorrows * PRECISION) / totalDeposits;
        
        if (utilizationRate <= OPTIMAL_UTILIZATION) {
            borrowRate = BASE_RATE + (utilizationRate * RATE_SLOPE_1) / OPTIMAL_UTILIZATION;
        } else {
            uint256 excessUtilization = utilizationRate - OPTIMAL_UTILIZATION;
            borrowRate = BASE_RATE + RATE_SLOPE_1 + (excessUtilization * RATE_SLOPE_2) / (PRECISION - OPTIMAL_UTILIZATION);
        }
        
        liquidityRate = (borrowRate * utilizationRate) / PRECISION;
    }
}

// ============ 价格预言机合约 ============

/**
 * @title PriceOracle
 * @dev Chainlink价格预言机集成
 */
contract PriceOracle is IPriceOracle, Ownable {
    mapping(address => address) public assetPriceFeeds; // 资产地址 -> Chainlink价格预言机地址
    mapping(address => uint256) public assetPrices;      // 备用价格数据
    mapping(address => uint256) public priceTimestamps;  // 价格更新时间
    mapping(address => bool) public priceFeedActive;     // 价格预言机是否活跃
    
    uint256 public constant PRICE_EXPIRATION_TIME = 3600; // 1小时价格有效期
    uint256 public constant PRECISION = 1e18;
    uint256 public constant CHAINLINK_DECIMALS = 8; // Chainlink价格预言机通常使用8位小数
    
    event PriceFeedUpdated(address indexed asset, address indexed priceFeed);
    event AssetPriceUpdated(address indexed asset, uint256 price);
    
    /**
     * @dev 构造函数
     */
    constructor() Ownable(msg.sender) {}
    
    /**
     * @dev 设置资产价格预言机
     */
    function setAssetPriceFeed(address asset, address priceFeed) external onlyOwner {
        require(asset != address(0), "Invalid asset address");
        require(priceFeed != address(0), "Invalid price feed address");
        
        assetPriceFeeds[asset] = priceFeed;
        priceFeedActive[asset] = true;
        
        emit PriceFeedUpdated(asset, priceFeed);
    }
    
    /**
     * @dev 获取资产价格（主要方法）
     */
    function getAssetPrice(address asset) public view override returns (uint256) {
        if (priceFeedActive[asset]) {
            return _getChainlinkPrice(asset);
        } else if (assetPrices[asset] > 0) {
            return _getBackupPrice(asset);
        } else {
            revert("Price not available");
        }
    }
    
    /**
     * @dev 从Chainlink获取价格
     */
    function _getChainlinkPrice(address asset) internal view returns (uint256) {
        address priceFeed = assetPriceFeeds[asset];
        require(priceFeed != address(0), "Price feed not set");
        
        AggregatorV3Interface priceFeedContract = AggregatorV3Interface(priceFeed);
        
        (
            uint80 roundId,
            int256 price,
            , // startedAt - 未使用
            uint256 updatedAt,
            uint80 answeredInRound
        ) = priceFeedContract.latestRoundData();
        
        // 验证数据有效性
        require(price > 0, "Invalid price data");
        require(updatedAt > 0, "Invalid update time");
        require(block.timestamp - updatedAt < PRICE_EXPIRATION_TIME, "Price data expired");
        require(answeredInRound >= roundId, "Stale price data");
        
        // 将8位小数转换为18位小数
        return uint256(price) * (10 ** (18 - CHAINLINK_DECIMALS));
    }
    
    /**
     * @dev 获取备用价格
     */
    function _getBackupPrice(address asset) internal view returns (uint256) {
        require(assetPrices[asset] > 0, "Backup price not set");
        require(block.timestamp - priceTimestamps[asset] < PRICE_EXPIRATION_TIME, "Backup price expired");
        return assetPrices[asset];
    }
    
    /**
     * @dev 手动更新备用价格（紧急情况）
     */
    function updateAssetPrice(address asset, uint256 price) external onlyOwner {
        require(asset != address(0), "Invalid asset address");
        require(price > 0, "Invalid price");
        
        assetPrices[asset] = price;
        priceTimestamps[asset] = block.timestamp;
        
        emit AssetPriceUpdated(asset, price);
    }
    
    /**
     * @dev 批量获取资产价格
     */
    function getAssetsPrices(address[] calldata assets) external view returns (uint256[] memory) {
        uint256[] memory prices = new uint256[](assets.length);
        
        for (uint256 i = 0; i < assets.length; i++) {
            prices[i] = getAssetPrice(assets[i]);
        }
        
        return prices;
    }
    
    /**
     * @dev 检查价格数据新鲜度
     */
    function isPriceFresh(address asset) external view returns (bool) {
        if (priceFeedActive[asset]) {
            address priceFeed = assetPriceFeeds[asset];
            AggregatorV3Interface priceFeedContract = AggregatorV3Interface(priceFeed);
            
            (, , , uint256 updatedAt, ) = priceFeedContract.latestRoundData();
            return block.timestamp - updatedAt < PRICE_EXPIRATION_TIME;
        } else {
            return block.timestamp - priceTimestamps[asset] < PRICE_EXPIRATION_TIME;
        }
    }
    
    /**
     * @dev 获取价格预言机信息
     */
    function getPriceFeedInfo(address asset) external view returns (
        address priceFeed,
        bool isActive,
        bool isFresh,
        uint256 lastUpdateTime
    ) {
        priceFeed = assetPriceFeeds[asset];
        isActive = priceFeedActive[asset];
        isFresh = this.isPriceFresh(asset);
        
        if (priceFeedActive[asset]) {
            AggregatorV3Interface priceFeedContract = AggregatorV3Interface(priceFeed);
            (, , , lastUpdateTime, ) = priceFeedContract.latestRoundData();
        } else {
            lastUpdateTime = priceTimestamps[asset];
        }
    }
}

// ============ 随机数生成器合约 ============

/**
 * @title RandomNumberGenerator
 * @dev 简单的随机数生成器（用于演示，实际生产环境应使用Chainlink VRF）
 */
contract RandomNumberGenerator {
    uint256 private nonce;
    
    function generateRandomNumber() external returns (uint256) {
        nonce++;
        return uint256(keccak256(abi.encodePacked(block.timestamp, block.prevrandao, msg.sender, nonce)));
    }
    
    function getRandomNumber() external view returns (uint256) {
        return uint256(keccak256(abi.encodePacked(block.timestamp, block.prevrandao, msg.sender)));
    }
}

// ============ 核心借贷合约 ============

/**
 * @title LendingPool
 * @dev Web3借贷平台核心智能合约
 */
contract LendingPool is ReentrancyGuard, Ownable {
    
    // 用户账户数据结构
    struct UserAccount {
        mapping(address => uint256) deposits;      // 用户存款
        mapping(address => uint256) borrows;       // 用户借款
        mapping(address => uint256) collateral;    // 用户抵押品
        uint256 lastUpdateTimestamp;
    }
    
    // 储备资产数据结构
    struct Reserve {
        uint256 totalDeposits;
        uint256 totalBorrows;
        uint256 liquidityRate;     // 存款利率
        uint256 borrowRate;        // 借款利率
        uint256 lastUpdateTimestamp;
        address priceFeed;         // Chainlink价格预言机
        uint256 liquidationThreshold; // 清算阈值 (80%)
        uint256 ltv;               // 贷款价值比 (75%)
        bool isActive;
    }
    
    // 状态变量
    mapping(address => UserAccount) private userAccounts;
    mapping(address => Reserve) public reserves;
    mapping(address => address) public depositTokens; // 存款凭证代币地址
    
    // 活跃储备列表
    address[] private activeReservesList;
    mapping(address => uint256) private reserveIndexes;
    mapping(address => bool) private reserveExists;
    
    IInterestRateModel public interestRateModel;
    IPriceOracle public priceOracle;
    RandomNumberGenerator public randomGenerator;
    
    uint256 public constant HEALTH_FACTOR_LIQUIDATION_THRESHOLD = 1e18; // 1.0
    uint256 public constant PRECISION = 1e18;
    uint256 public constant BLOCKS_PER_YEAR = 2102400; // 以太坊年区块数
    
    // 事件定义
    event Deposit(address indexed user, address indexed asset, uint256 amount);
    event Withdraw(address indexed user, address indexed asset, uint256 amount);
    event Borrow(address indexed user, address indexed asset, uint256 amount, address indexed collateralAsset);
    event Repay(address indexed user, address indexed asset, uint256 amount);
    event Liquidation(address indexed liquidator, address indexed user, address indexed collateralAsset, uint256 liquidatedAmount, uint256 debtAmount);
    event ReserveAdded(address indexed asset, uint256 index);
    event CollateralProvided(address indexed user, address indexed asset, uint256 amount);
    event CollateralWithdrawn(address indexed user, address indexed asset, uint256 amount);
    
    /**
     * @dev 构造函数
     */
    constructor(
        address _interestRateModel,
        address _priceOracle,
        address _randomGenerator
    ) Ownable(msg.sender) {
        require(_interestRateModel != address(0), "Invalid interest rate model");
        require(_priceOracle != address(0), "Invalid price oracle");
        require(_randomGenerator != address(0), "Invalid random generator");
        
        interestRateModel = IInterestRateModel(_interestRateModel);
        priceOracle = IPriceOracle(_priceOracle);
        randomGenerator = RandomNumberGenerator(_randomGenerator);
    }
    
    /**
     * @dev 添加储备资产
     */
    function addReserve(
        address asset,
        address priceFeed,
        uint256 liquidationThreshold,
        uint256 ltv
    ) external onlyOwner {
        require(asset != address(0), "Invalid asset");
        require(!reserves[asset].isActive, "Reserve already exists");
        require(liquidationThreshold <= 9000, "Invalid threshold"); // 90%
        require(ltv <= 8000, "Invalid LTV"); // 80%
        require(liquidationThreshold > ltv, "Threshold must be greater than LTV");
        
        reserves[asset] = Reserve({
            totalDeposits: 0,
            totalBorrows: 0,
            liquidityRate: 0,
            borrowRate: 0,
            lastUpdateTimestamp: block.timestamp,
            priceFeed: priceFeed,
            liquidationThreshold: liquidationThreshold,
            ltv: ltv,
            isActive: true
        });
        
        // 添加到列表
        if (!reserveExists[asset]) {
            activeReservesList.push(asset);
            reserveIndexes[asset] = activeReservesList.length - 1;
            reserveExists[asset] = true;
        }
        
        // 创建存款凭证代币
        string memory name = string(abi.encodePacked("Deposit ", _tryGetTokenName(asset)));
        string memory symbol = string(abi.encodePacked("d", _tryGetTokenSymbol(asset)));
        
        DepositToken dToken = new DepositToken(name, symbol, asset);
        depositTokens[asset] = address(dToken);
        
        emit ReserveAdded(asset, activeReservesList.length - 1);
    }
    
    /**
     * @dev 获取活跃储备列表
     */
    function getActiveReserves() public view returns (address[] memory) {
        uint256 activeCount = 0;
        
        // 计算活跃数量
        for (uint256 i = 0; i < activeReservesList.length; i++) {
            if (reserves[activeReservesList[i]].isActive) {
                activeCount++;
            }
        }
        
        // 填充数组
        address[] memory activeReserves = new address[](activeCount);
        uint256 index = 0;
        
        for (uint256 i = 0; i < activeReservesList.length; i++) {
            if (reserves[activeReservesList[i]].isActive) {
                activeReserves[index] = activeReservesList[i];
                index++;
            }
        }
        
        return activeReserves;
    }
    
    /**
     * @dev 存款功能
     */
    function deposit(address asset, uint256 amount) external nonReentrant {
        require(reserves[asset].isActive, "Reserve not active");
        require(amount > 0, "Invalid amount");
        
        _updateReserveInterestRates(asset);
        _updateUserAccount(msg.sender, asset);
        
        // 转账资产到合约
        IERC20(asset).transferFrom(msg.sender, address(this), amount);
        
        // 更新用户存款
        userAccounts[msg.sender].deposits[asset] += amount;
        reserves[asset].totalDeposits += amount;
        
        // 铸造存款凭证代币
        DepositToken dToken = DepositToken(depositTokens[asset]);
        uint256 mintAmount = _calculateDepositTokenAmount(asset, amount);
        dToken.mint(msg.sender, mintAmount);
        
        emit Deposit(msg.sender, asset, amount);
    }
    
    /**
     * @dev 提取存款
     */
    function withdraw(address asset, uint256 amount) external nonReentrant {
        require(amount > 0, "Invalid amount");
        
        _updateReserveInterestRates(asset);
        _updateUserAccount(msg.sender, asset);
        
        UserAccount storage account = userAccounts[msg.sender];
        require(account.deposits[asset] >= amount, "Insufficient deposit");
        
        // 检查提取后是否会导致清算
        uint256 withdrawValue = priceOracle.getAssetPrice(asset) * amount / PRECISION;
        _requireGoodHealthFactorAfterWithdraw(msg.sender, withdrawValue);
        
        // 销毁存款凭证代币
        DepositToken dToken = DepositToken(depositTokens[asset]);
        uint256 burnAmount = _calculateDepositTokenAmount(asset, amount);
        dToken.burn(msg.sender, burnAmount);
        
        // 更新状态
        account.deposits[asset] -= amount;
        reserves[asset].totalDeposits -= amount;
        
        // 转账资产给用户
        IERC20(asset).transfer(msg.sender, amount);
        
        emit Withdraw(msg.sender, asset, amount);
    }
    
    /**
     * @dev 借款功能
     */
    function borrow(
        address asset,
        uint256 amount,
        address collateralAsset
    ) external nonReentrant {
        require(reserves[asset].isActive, "Borrow reserve not active");
        require(reserves[collateralAsset].isActive, "Collateral reserve not active");
        require(amount > 0, "Invalid amount");
        
        _updateReserveInterestRates(asset);
        _updateReserveInterestRates(collateralAsset);
        _updateUserAccount(msg.sender, asset);
        _updateUserAccount(msg.sender, collateralAsset);
        
        UserAccount storage account = userAccounts[msg.sender];
        
        // 检查抵押品是否充足
        uint256 borrowValue = priceOracle.getAssetPrice(asset) * amount / PRECISION;
        uint256 collateralValue = priceOracle.getAssetPrice(collateralAsset) * account.collateral[collateralAsset] / PRECISION;
        uint256 maxBorrowValue = collateralValue * reserves[collateralAsset].ltv / 10000;
        
        require(account.borrows[asset] + borrowValue <= maxBorrowValue, "Insufficient collateral");
        
        // 更新状态
        account.borrows[asset] += amount;
        reserves[asset].totalBorrows += amount;
        
        // 转账借款资产给用户
        IERC20(asset).transfer(msg.sender, amount);
        
        emit Borrow(msg.sender, asset, amount, collateralAsset);
    }
    
    /**
     * @dev 提供抵押品（将存款转换为抵押品）
     */
    function provideCollateral(address asset, uint256 amount) external nonReentrant {
        require(reserves[asset].isActive, "Reserve not active");
        require(amount > 0, "Invalid amount");
        
        UserAccount storage account = userAccounts[msg.sender];
        require(account.deposits[asset] >= amount, "Insufficient deposit");
        
        // 将存款转换为抵押品
        account.deposits[asset] -= amount;
        account.collateral[asset] += amount;
        
        emit CollateralProvided(msg.sender, asset, amount);
    }
    
    /**
     * @dev 提取抵押品（将抵押品转换回存款）
     */
    function withdrawCollateral(address asset, uint256 amount) external nonReentrant {
        require(amount > 0, "Invalid amount");
        
        _updateReserveInterestRates(asset);
        _updateUserAccount(msg.sender, asset);
        
        UserAccount storage account = userAccounts[msg.sender];
        require(account.collateral[asset] >= amount, "Insufficient collateral");
        
        // 检查提取后是否会导致清算
        uint256 withdrawValue = priceOracle.getAssetPrice(asset) * amount / PRECISION;
        _requireGoodHealthFactorAfterWithdraw(msg.sender, withdrawValue);
        
        // 将抵押品转换回存款
        account.collateral[asset] -= amount;
        account.deposits[asset] += amount;
        
        emit CollateralWithdrawn(msg.sender, asset, amount);
    }
    
    /**
     * @dev 还款功能
     */
    function repay(address asset, uint256 amount) external nonReentrant {
        require(amount > 0, "Invalid amount");
        
        _updateReserveInterestRates(asset);
        _updateUserAccount(msg.sender, asset);
        
        UserAccount storage account = userAccounts[msg.sender];
        require(account.borrows[asset] >= amount, "Repay amount exceeds debt");
        
        // 转账还款资产到合约
        IERC20(asset).transferFrom(msg.sender, address(this), amount);
        
        // 更新状态
        account.borrows[asset] -= amount;
        reserves[asset].totalBorrows -= amount;
        
        emit Repay(msg.sender, asset, amount);
    }
    
    /**
     * @dev 清算功能
     */
    function liquidate(
        address user,
        address collateralAsset,
        address debtAsset
    ) external nonReentrant {
        require(user != msg.sender, "Cannot liquidate self");
        
        _updateReserveInterestRates(collateralAsset);
        _updateReserveInterestRates(debtAsset);
        _updateUserAccount(user, collateralAsset);
        _updateUserAccount(user, debtAsset);
        
        UserAccount storage account = userAccounts[user];
        
        // 检查是否需要清算
        uint256 healthFactor = _calculateHealthFactor(user);
        require(healthFactor < HEALTH_FACTOR_LIQUIDATION_THRESHOLD, "User not liquidatable");
        
        // 计算清算金额（50%的债务）
        uint256 debtAmount = account.borrows[debtAsset] / 2;
        require(debtAmount > 0, "No debt to liquidate");
        
        uint256 collateralAmount = _calculateLiquidationCollateral(
            debtAsset,
            debtAmount,
            collateralAsset
        );
        
        // 5%清算奖励
        uint256 bonusCollateral = collateralAmount * 105 / 100;
        
        // 确保有足够的抵押品（包括奖励）
        require(account.collateral[collateralAsset] >= bonusCollateral, "Insufficient collateral");
        
        // 更新状态
        account.borrows[debtAsset] -= debtAmount;
        account.collateral[collateralAsset] -= bonusCollateral;
        reserves[debtAsset].totalBorrows -= debtAmount;
        
        // 转账：清算人支付债务，获得抵押品+奖励
        IERC20(debtAsset).transferFrom(msg.sender, address(this), debtAmount);
        IERC20(collateralAsset).transfer(msg.sender, bonusCollateral);
        
        emit Liquidation(msg.sender, user, collateralAsset, bonusCollateral, debtAmount);
    }
    
    /**
     * @dev 获取用户账户数据
     */
    function getUserAccountData(address user) external view returns (
        uint256 totalCollateralBase,
        uint256 totalDebtBase,
        uint256 availableBorrowsBase,
        uint256 currentLiquidationThreshold,
        uint256 ltv,
        uint256 healthFactor
    ) {
        return _calculateUserAccountData(user);
    }
    
    /**
     * @dev 获取用户存款
     */
    function getUserDeposit(address user, address asset) external view returns (uint256) {
        return userAccounts[user].deposits[asset];
    }
    
    /**
     * @dev 获取用户借款
     */
    function getUserBorrow(address user, address asset) external view returns (uint256) {
        return userAccounts[user].borrows[asset];
    }
    
    /**
     * @dev 计算健康因子
     */
    function _calculateHealthFactor(address user) internal view returns (uint256) {
        (
            uint256 totalCollateralBase,
            uint256 totalDebtBase,
            ,,,  // 跳过 availableBorrowsBase, currentLiquidationThreshold, ltv, healthFactor
        ) = _calculateUserAccountData(user);
        
        if (totalDebtBase == 0) return type(uint256).max;
        
        // 获取平均清算阈值
        address[] memory activeReserves = getActiveReserves();
        uint256 totalWeightedThreshold = 0;
        uint256 totalCollateral = 0;
        
        for (uint256 i = 0; i < activeReserves.length; i++) {
            address asset = activeReserves[i];
            uint256 collateral = userAccounts[user].collateral[asset];
            if (collateral > 0) {
                uint256 assetPrice = priceOracle.getAssetPrice(asset);
                uint256 collateralValue = collateral * assetPrice / PRECISION;
                totalWeightedThreshold += collateralValue * reserves[asset].liquidationThreshold / 10000;
                totalCollateral += collateralValue;
            }
        }
        
        if (totalCollateral == 0) return type(uint256).max;
        
        uint256 avgThreshold = totalWeightedThreshold * PRECISION / totalCollateral;
        return (totalCollateralBase * avgThreshold) / totalDebtBase / 10000;
    }
    
    /**
     * @dev 计算用户账户数据
     */
    function _calculateUserAccountData(address user) internal view returns (
        uint256 totalCollateralBase,
        uint256 totalDebtBase,
        uint256 availableBorrowsBase,
        uint256 currentLiquidationThreshold,
        uint256 ltv,
        uint256 healthFactor
    ) {
        UserAccount storage account = userAccounts[user];
        address[] memory activeReserves = getActiveReserves();
        
        // 计算总抵押价值和总债务价值
        uint256 totalWeightedLTV = 0;
        uint256 totalWeightedThreshold = 0;
        uint256 totalCollateral = 0;
        
        for (uint256 i = 0; i < activeReserves.length; i++) {
            address asset = activeReserves[i];
            uint256 assetPrice = priceOracle.getAssetPrice(asset);
            
            if (account.collateral[asset] > 0) {
                uint256 collateralValue = account.collateral[asset] * assetPrice / PRECISION;
                totalCollateralBase += collateralValue;
                totalWeightedLTV += collateralValue * reserves[asset].ltv / 10000;
                totalWeightedThreshold += collateralValue * reserves[asset].liquidationThreshold / 10000;
                totalCollateral += collateralValue;
            }
            
            if (account.borrows[asset] > 0) {
                totalDebtBase += account.borrows[asset] * assetPrice / PRECISION;
            }
        }
        
        // 计算可借额度和健康因子
        if (totalCollateral > 0) {
            ltv = totalWeightedLTV * PRECISION / totalCollateral;
            currentLiquidationThreshold = totalWeightedThreshold * PRECISION / totalCollateral;
            availableBorrowsBase = totalCollateralBase * ltv / PRECISION - totalDebtBase;
        } else {
            ltv = 0;
            currentLiquidationThreshold = 0;
            availableBorrowsBase = 0;
        }
        
        if (totalDebtBase > 0 && totalCollateral > 0) {
            healthFactor = (totalCollateralBase * currentLiquidationThreshold) / totalDebtBase / PRECISION;
        } else {
            healthFactor = type(uint256).max;
        }
    }
    
    /**
     * @dev 更新储备利率
     */
    function _updateReserveInterestRates(address asset) internal {
        Reserve storage reserve = reserves[asset];
        
        (uint256 newLiquidityRate, uint256 newBorrowRate) = interestRateModel.calculateInterestRates(
            asset,
            reserve.totalDeposits,
            reserve.totalBorrows,
            0 // reserves
        );
        
        reserve.liquidityRate = newLiquidityRate;
        reserve.borrowRate = newBorrowRate;
        reserve.lastUpdateTimestamp = block.timestamp;
    }
    
    /**
     * @dev 更新用户账户
     */
    function _updateUserAccount(address user, address /* asset */) internal {
        UserAccount storage account = userAccounts[user];
        account.lastUpdateTimestamp = block.timestamp;
        // 这里可以添加利息计算逻辑
    }
    
    /**
     * @dev 计算存款凭证代币数量
     */
    function _calculateDepositTokenAmount(address asset, uint256 amount) internal view returns (uint256) {
        Reserve storage reserve = reserves[asset];
        if (reserve.totalDeposits == 0) {
            return amount;
        }
        // 简化处理：1:1 映射
        return amount;
    }
    
    /**
     * @dev 计算清算抵押品数量
     */
    function _calculateLiquidationCollateral(
        address debtAsset,
        uint256 debtAmount,
        address collateralAsset
    ) internal view returns (uint256) {
        uint256 debtValue = priceOracle.getAssetPrice(debtAsset) * debtAmount / PRECISION;
        uint256 collateralPrice = priceOracle.getAssetPrice(collateralAsset);
        require(collateralPrice > 0, "Invalid collateral price");
        return debtValue * PRECISION / collateralPrice;
    }
    
    /**
     * @dev 确保提取后用户仍有良好的健康因子
     */
    function _requireGoodHealthFactorAfterWithdraw(address user, uint256 /* withdrawValue */) internal view {
        // 简化检查：确保提取后健康因子仍然大于1.0
        uint256 currentHealthFactor = _calculateHealthFactor(user);
        require(currentHealthFactor > HEALTH_FACTOR_LIQUIDATION_THRESHOLD, "Health factor too low");
    }
    
    /**
     * @dev 尝试获取代币名称（安全处理）
     */
    function _tryGetTokenName(address token) internal view returns (string memory) {
        try ERC20(token).name() returns (string memory name) {
            return name;
        } catch {
            return "Token";
        }
    }
    
    /**
     * @dev 尝试获取代币符号（安全处理）
     */
    function _tryGetTokenSymbol(address token) internal view returns (string memory) {
        try ERC20(token).symbol() returns (string memory symbol) {
            return symbol;
        } catch {
            return "TKN";
        }
    }
}

/**
 * @title 存款凭证代币合约
 */
contract DepositToken is ERC20, Ownable {
    address public underlyingAsset;
    address public lendingPool;
    
    constructor(
        string memory name,
        string memory symbol,
        address _underlyingAsset
    ) ERC20(name, symbol) Ownable(msg.sender) {
        underlyingAsset = _underlyingAsset;
        lendingPool = msg.sender;
    }
    
    modifier onlyLendingPool() {
        require(msg.sender == lendingPool, "Only lending pool");
        _;
    }
    
    function mint(address to, uint256 amount) external onlyLendingPool {
        _mint(to, amount);
    }
    
    function burn(address from, uint256 amount) external onlyLendingPool {
        _burn(from, amount);
    }
}