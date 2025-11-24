threads=4
nthreads=4

days=1
timestamp=$(date +"%Y-%m-%d %H:%M:%S")
echo "==========Running script on instance: $timestamp; $days thread=$threads float32, scale ==========" >> framework_res.txt
echo "==========Running script on instance: $timestamp; $days thread=$threads td==========" >> td_res.txt
echo "==========Running script on instance: $timestamp; $days thread=$threads uc==========" >> uc_res.txt
for instance in $(cat instances.txt); do
    julia --threads=$threads --project="../HPR-LP2" test.jl -dataset $instance -threads $nthreads -scale -fom -heuristic -extend -days $days 2>&1
    julia --threads=$threads --project="../HPR-LP" test_td.jl -dataset $instance -threads $nthreads -extend -days $days 2>&1
    julia --threads=$threads --project="../HPR-LP" test_uc.jl -dataset $instance -threads $nthreads -extend -days $days 2>&1
done


days=2
timestamp=$(date +"%Y-%m-%d %H:%M:%S")
echo "==========Running script on instance: $timestamp; $days thread=$threads float32, scale ==========" >> framework_res.txt
echo "==========Running script on instance: $timestamp; $days thread=$threads td==========" >> td_res.txt
echo "==========Running script on instance: $timestamp; $days thread=$threads uc==========" >> uc_res.txt
for instance in $(cat instances.txt); do
    julia --threads=$threads --project="../HPR-LP2" test.jl -dataset $instance -threads $nthreads -scale -fom -heuristic -extend -days $days 2>&1 | tee ./logs/admm_${days}/${instance}.log;
    julia --threads=$threads --project="../HPR-LP" test_td.jl -dataset $instance -threads $nthreads -extend -days $days 2>&1 | tee ./logs/td_${days}/${instance}.log;
    julia --threads=$threads --project="../HPR-LP" test_uc.jl -dataset $instance -threads $nthreads -extend -days $days 2>&1 | tee ./logs/uc_${days}/${instance}.log;
done


days=4
timestamp=$(date +"%Y-%m-%d %H:%M:%S")
echo "==========Running script on instance: $timestamp; $days thread=$threads float32, scale ==========" >> framework_res.txt
echo "==========Running script on instance: $timestamp; $days thread=$threads td==========" >> td_res.txt
echo "==========Running script on instance: $timestamp; $days thread=$threads uc==========" >> uc_res.txt
for instance in $(cat instances.txt); do
    julia --threads=$threads --project="../HPR-LP2" test.jl -dataset $instance -threads $nthreads -scale -fom -heuristic -extend -days $days 2>&1 | tee ./logs/admm_${days}/${instance}.log;
    julia --threads=$threads --project="../HPR-LP" test_td.jl -dataset $instance -threads $nthreads -extend -days $days 2>&1 | tee ./logs/td_${days}/${instance}.log;
    julia --threads=$threads --project="../HPR-LP" test_uc.jl -dataset $instance -threads $nthreads -extend -days $days 2>&1 | tee ./logs/uc_${days}/${instance}.log;
done


days=6
timestamp=$(date +"%Y-%m-%d %H:%M:%S")
echo "==========Running script on instance: $timestamp; $days thread=$threads float32, scale ==========" >> framework_res.txt
echo "==========Running script on instance: $timestamp; $days thread=$threads td==========" >> td_res.txt
echo "==========Running script on instance: $timestamp; $days thread=$threads uc==========" >> uc_res.txt
for instance in $(cat instances.txt); do
    julia --threads=$threads --project="../HPR-LP2" test.jl -dataset $instance -threads $nthreads -scale -fom -heuristic -extend -days $days 2>&1 | tee ./logs/admm_${days}/${instance}.log;
    julia --threads=$threads --project="../HPR-LP" test_td.jl -dataset $instance -threads $nthreads -extend -days $days 2>&1 | tee ./logs/td_${days}/${instance}.log;
    julia --threads=$threads --project="../HPR-LP" test_uc.jl -dataset $instance -threads $nthreads -extend -days $days 2>&1 | tee ./logs/uc_${days}/${instance}.log;
done




################################ highs experiments #################################
days=1
timestamp=$(date +"%Y-%m-%d %H:%M:%S")
echo "==========Running script on instance: $timestamp; $days thread=$threads float32, scale highs==========" >> framework_res.txt
for instance in $(cat instances.txt); do
    julia --threads=$threads --project="../HPR-LP2" test.jl -dataset $instance -threads $nthreads -scale -fom -heuristic -extend -days $days 2>&1 | tee ./logs/admm_${days}/${instance}_highs.log;
done


days=2
timestamp=$(date +"%Y-%m-%d %H:%M:%S")
echo "==========Running script on instance: $timestamp; $days thread=$threads float32, scale highs==========" >> framework_res.txt
for instance in $(cat instances.txt); do
    julia --threads=$threads --project="../HPR-LP2" test.jl -dataset $instance -threads $nthreads -scale -fom -heuristic -extend -days $days 2>&1 | tee ./logs/admm_${days}/${instance}_highs.log;
done


days=4
timestamp=$(date +"%Y-%m-%d %H:%M:%S")
echo "==========Running script on instance: $timestamp; $days thread=$threads float32, scale highs==========" >> framework_res.txt
for instance in $(cat instances.txt); do
    julia --threads=$threads --project="../HPR-LP2" test.jl -dataset $instance -threads $nthreads -scale -fom -heuristic -extend -days $days 2>&1 | tee ./logs/admm_${days}/${instance}_highs.log;
done


days=6
timestamp=$(date +"%Y-%m-%d %H:%M:%S")
echo "==========Running script on instance: $timestamp; $days thread=$threads float32, scale highs==========" >> framework_res.txt
for instance in $(cat instances.txt); do
    julia --threads=$threads --project="../HPR-LP2" test.jl -dataset $instance -threads $nthreads -scale -fom -heuristic -extend -days $days 2>&1 | tee ./logs/admm_${days}/${instance}_highs.log;
done



################################ subhour experiments #################################
timestamp=$(date +"%Y-%m-%d %H:%M:%S")
echo "==========Running script on instance: $timestamp; $days thread=$threads float32, scale subhour ==========" >> framework_subhour_res.txt
for instance in $(cat instances.txt); do
    julia --threads=$threads --project="../HPR-LP2" test.jl -dataset $instance -threads $nthreads -scale -fom -heuristic -subhour 2>&1 | tee ./logs/admm_${days}/${instance}_subhour_highs.log;
done


timestamp=$(date +"%Y-%m-%d %H:%M:%S")
echo "==========Running script on instance: $timestamp; thread=$threads uc subhour ==========" >> uc_res.txt
for instance in $(cat instances.txt); do
    julia --threads=$threads --project="../HPR-LP" test_td.jl -dataset $instance -threads $nthreads -subhour 2>&1 | tee ./logs/td_${days}/${instance}_subhour.log;
    julia --threads=$threads --project="../HPR-LP" test_uc.jl -dataset $instance -threads $nthreads -subhour 2>&1 | tee ./logs/uc/${instance}_subhour.log;
done