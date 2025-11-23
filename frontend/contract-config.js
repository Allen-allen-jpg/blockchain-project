// 合约配置和地址
// 部署后请更新此文件中的合约地址

// 部署的合约地址（部署后更新）
export const CONTRACT_ADDRESSES = {
  // 主网地址（部署后更新）
  mainnet: {
    interestRateModel: '',
    priceOracle: '',
    randomGenerator: '',
    lendingPool: ''
  },
  // 测试网地址（部署后更新）
  sepolia: {
    interestRateModel: '0xBd8d98C1FEC2d0749EAe181F716098c18c07be01',
    priceOracle: '0xef01F9F2AaF01A47E0eAfc5138AAD30d10DDfb15',
    randomGenerator: '0x28E60950E42Fdc22E6db519bD805b67d3989D869',
    lendingPool: '0x6199581Ffb387d0B4b46397ea3C2C731fc04B842'
  },
  // 本地开发地址
  localhost: {
    interestRateModel: '',
    priceOracle: '',
    randomGenerator: '',
    lendingPool: ''
  }
};

// Chainlink 价格预言机地址（根据网络选择）
export const CHAINLINK_PRICE_FEEDS = {
  // Sepolia 测试网
  sepolia: {
    ETH_USD: '0x694AA1769357215DE4FAC081bf1f309aDC325306',
    BTC_USD: '0x1b44F3514812d835EB1BDB0acB33d3fA3351Ee43',
    // 添加更多价格源...
  },
  // 主网
  mainnet: {
    ETH_USD: '0x5f4eC3Df9cbd43714FE2740f5E3616155c5b8419',
    BTC_USD: '0xF4030086522a5bEEa4988F8cA5B36dbC97BeE88c',
    // 添加更多价格源...
  }
};

// 网络配置
export const NETWORK_CONFIG = {
  mainnet: {
    chainId: 1,
    name: 'Ethereum Mainnet',
    rpcUrl: 'https://eth-mainnet.g.alchemy.com/v2/YOUR_API_KEY',
    explorer: 'https://etherscan.io'
  },
  sepolia: {
    chainId: 11155111,
    name: 'Sepolia Testnet',
    rpcUrl: 'https://eth-sepolia.g.alchemy.com/v2/YOUR_API_KEY',
    explorer: 'https://sepolia.etherscan.io'
  },
  localhost: {
    chainId: 1337,
    name: 'Localhost',
    rpcUrl: 'http://localhost:8545',
    explorer: ''
  }
};

// 获取当前网络的合约地址
export function getContractAddresses(network = 'localhost') {
  return CONTRACT_ADDRESSES[network] || CONTRACT_ADDRESSES.localhost;
}

// 获取当前网络的配置
export function getNetworkConfig(network = 'localhost') {
  return NETWORK_CONFIG[network] || NETWORK_CONFIG.localhost;
}

