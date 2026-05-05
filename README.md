# mysa

`mysa` 是一个独立的 SAURIA systolic array 仿真工程，用 Verilator 验证
FP16/FP32 FMA 阵列。阵列尺寸参数化，支持 `1x1` 到 `32x32`。

默认配置：

- `FP_WIDTH=32`
- `ARRAY_X=16`
- `ARRAY_Y=8`
- `TEST_K=6`
- FP32 默认使用 `SIM_FAST_MODEL=1`

## 依赖

需要 `make`、`g++`、`python3`、`verilator`、`cocotb`。

Ubuntu/Debian:

```bash
sudo apt-get update
sudo apt-get install -y make g++ python3 python3-pip verilator
python3 -m pip install --user cocotb
```

Fedora:

```bash
sudo dnf install -y make gcc-c++ python3 python3-pip verilator
python3 -m pip install --user cocotb
```


## 验证策略

当前推荐把验证分成三类：

| 验证类型 | 命令入口 | 用途 |
| --- | --- | --- |
| cocotb + fast model | `make SIM_FAST_MODEL=1 ...` | 验证参数、接口、总线 pack/unpack、大尺寸索引。 |
| cocotb + 真实 RTL | `make SIM_FAST_MODEL=0 ...` | 小尺寸检查 cocotb testbench 和真实 RTL 连接。 |
| C++ Verilator + 真实 RTL | `make rtl-smoke ...` | 真实 RTL 算法主验证。 |

注意：真实 RTL 路径是：

```text
mysa_fp_array -> sa_array -> sa_processing_element -> fma_wrapper -> fpnew_fma
```

fast model 不走这条真实 PE/FMA 路径，只用于快速检查大尺寸接口和数据流。

## 怎么跑

在 `mysa` 目录内运行下面命令；如果在上一级目录，把命令改成
`make -C mysa ...`。

默认 FP32 快速验证，走 cocotb + fast model：

```bash
make
```

32x32 参数/接口验证，走 cocotb + fast model：

```bash
make ARRAY_X=32 ARRAY_Y=32 SIM_FAST_MODEL=1 TEST_CASES=basic
```

FP32 真实 RTL 最小 cocotb 连接检查：

```bash
make SIM_FAST_MODEL=0 ARRAY_X=2 ARRAY_Y=2 TEST_K=4 TEST_CASES=basic
```

FP16 真实 RTL 最小 cocotb 连接检查：

```bash
make FP_WIDTH=16 ARRAY_X=1 ARRAY_Y=1 TEST_K=2 TEST_CASES=basic
```

FP32 真实 RTL 随机算法主验证，走 C++ Verilator harness：

```bash
make rtl-smoke ARRAY_X=4 ARRAY_Y=4 TEST_K=4
```

换随机输入 seed：

```bash
make rtl-smoke ARRAY_X=32 ARRAY_Y=32 TEST_K=32 RTL_SMOKE_SEED=123
```

## 三类验证的区别

`SIM_FAST_MODEL=1`：

- 只支持 FP32。
- 用轻量 FMA 行为模型替代真实 `fpnew_fma`。
- 仍然走 cocotb。
- 适合验证大尺寸参数、端口宽度、pack/unpack、systolic skew 和输出索引。
- 不等价于真实 RTL sign-off。

`SIM_FAST_MODEL=0`：

- 走 cocotb。
- 使用真实 RTL：`mysa_fp_array -> sa_array -> sa_processing_element -> fma_wrapper -> fpnew_fma`。
- 适合小阵列连接检查，不建议作为 4x4 以上主验证。

`rtl-smoke`：

- 使用真实 FP32 RTL。
- 不经过 cocotb/VPI，直接用 Verilator C++ 驱动顶层。
- 输入是确定性随机矩阵，默认 `RTL_SMOKE_SEED=1`。
- 当前推荐用于真实 RTL 算法主验证。

## 常用参数

| 参数 | 默认值 | 说明 |
| --- | ---: | --- |
| `FP_WIDTH` | `32` | 浮点位宽，支持 `16` 或 `32`。 |
| `ARRAY_X` | `16` | 阵列列数，范围 `1..ARRAY_MAX_DIM`。 |
| `ARRAY_Y` | `8` | 阵列行数，范围 `1..ARRAY_MAX_DIM`。 |
| `ARRAY_MAX_DIM` | `32` | 阵列行/列上限，目前最大 `32`。 |
| `TEST_K` | `6` | GEMM 内积维度。 |
| `TEST_CASES` | `basic,zeros,signed,fractional` | cocotb 测试 case 列表。 |
| `SIM_FAST_MODEL` | FP32 默认 `1` | `1` 为 FP32 快速模型，`0` 为真实 RTL。 |
| `RTL_SMOKE_SEED` | `1` | `rtl-smoke` 随机矩阵 seed。 |
| `FAST_SIM` | `0` | 开启 `-O3 -march=native`，适合重复长跑。 |
| `JOBS` | `nproc` | C++ 编译并行数。 |

清理当前参数对应的 build：

```bash
make clean
```

不同参数会使用不同的 `sim_build/...` 子目录。

## 当前限制

当前 PE 只有一个本地累加寄存器 `mac_q`，反馈路径是：

```text
mac_q -> FMA -> mac_q
```

所以 `FMA_PIPE_STAGES` 必须保持 `0`。如果以后要给 FP32 FMA 加内部流水，
需要同步改 PE 的累加架构，不能只改流水参数。
