// 部署借贷协议完整脚本
// 使用 ethers.js 库部署所有合约
// 部署顺序：InterestRateModel -> PriceOracle -> RandomNumberGenerator -> LendingPool

import { deploy } from './ethers-lib'

interface DeploymentResult {
  interestRateModel: string;
  priceOracle: string;
  randomGenerator: string;
  lendingPool: string;
}

async function main() {
  try {
    console.log('开始部署借贷协议...\n');

    // 1. 部署利率模型合约（无需构造函数参数）
    console.log('1. 部署 InterestRateModel...');
    const interestRateModel = await deploy('InterestRateModel', []);
    console.log(`   ✓ InterestRateModel 地址: ${interestRateModel.address}\n`);

    // 2. 部署价格预言机合约（无需构造函数参数）
    console.log('2. 部署 PriceOracle...');
    const priceOracle = await deploy('PriceOracle', []);
    console.log(`   ✓ PriceOracle 地址: ${priceOracle.address}\n`);

    // 3. 部署随机数生成器合约（无需构造函数参数）
    console.log('3. 部署 RandomNumberGenerator...');
    const randomGenerator = await deploy('RandomNumberGenerator', []);
    console.log(`   ✓ RandomNumberGenerator 地址: ${randomGenerator.address}\n`);

    // 4. 部署核心借贷池合约（需要前面三个合约的地址）
    console.log('4. 部署 LendingPool...');
    const lendingPool = await deploy('LendingPool', [
      interestRateModel.address,
      priceOracle.address,
      randomGenerator.address
    ]);
    console.log(`   ✓ LendingPool 地址: ${lendingPool.address}\n`);

    // 输出部署结果
    const deploymentInfo: DeploymentResult = {
      interestRateModel: interestRateModel.address,
      priceOracle: priceOracle.address,
      randomGenerator: randomGenerator.address,
      lendingPool: lendingPool.address
    };

    console.log('========================================');
    console.log('部署完成！合约地址：');
    console.log('========================================');
    console.log(JSON.stringify(deploymentInfo, null, 2));
    console.log('========================================\n');

    // 保存部署信息到文件（可选）
    console.log('提示：请保存以上地址信息，用于前端集成。');

 } catch (e) {
    if (e instanceof Error) {
      console.error('部署失败:', e.message);
      console.error(e.stack);
    } else {
      console.error('未知错误:', e);
    }
  }
}
main();
