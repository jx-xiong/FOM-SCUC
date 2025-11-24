push!(LOAD_PATH, joinpath(@__DIR__, ".", "src"))
using HPRUC

# using HPRUC

using Gurobi
using JuMP
using JSON

import Base.Threads: @threads


function main()
    nthreads = 1
    println("Checking args")
    parsed = Dict{String,String}()
    i = 1
    while i <= length(ARGS)
        if startswith(ARGS[i], "-")
            # this one is an argument identifier
            key = ARGS[i][2:end]  # remove the leading "-"
            # check if the next one is value
            if i + 1 <= length(ARGS) && ~startswith(ARGS[i+1], "-")
                # Next is value, this one comes with value
                parsed[key] = ARGS[i+1]
                i += 2
            else
                # Next is not, this is a bool arg
                parsed[key] = "True"
                i += 1
            end
        else
            error("Unexpected argument format: $(ARGS[i])")
        end
    end

    # obtain all keys
    if haskey(parsed, "dataset")
        dataset_name = parsed["dataset"]
        @info "Setting dataset_name to $(dataset_name)"
    else
        error("Missing critical arg: dataset")
    end

    if haskey(parsed, "threads")
        nthreads = parse(Int, parsed["threads"])
        @info "Setting nthreads to $(nthreads)"
    end

    if haskey(parsed, "subhour")
        subhour = true
        @info "Setting subhour to $(subhour)"
    else
        subhour = false
    end

    if haskey(parsed, "extend")
        extend = true
        @info "Setting extend to $(extend)"
    else
        extend = false
    end

    if haskey(parsed, "days")
        days = parse(Int, parsed["days"])
        @info "Setting days to $(days)"
    else
        days = 4
    end
    
    println("Finished loading args")
    date = "2017-11-10"
    if subhour
        fstt = "matpower/$(dataset_name)/" * date
        ori_is = HPRUC.read_benchmark(fstt, scale=false)
        run(`python ./instances/matpower_subhour/dataset_transformer.py --dataset $(dataset_name) --interpolate`, wait=true)
        fstt = "matpower_subhour/$(dataset_name)/" * date
        gap_limit = 1e-2
        two_phase_gap = true
    elseif extend
        fstt = "matpower/$(dataset_name)/" * date
        ori_is = HPRUC.read_benchmark(fstt, scale=false)
        run(`python ./instances/matpower_extend/matpower_extend.py --instance $(dataset_name) --days $(days)`, wait=true)
        fstt = "matpower_extend/$(dataset_name)/" * date
        gap_limit = 1e-2
        two_phase_gap = true
    else
        fstt = "matpower/$(dataset_name)/" * date
        gap_limit = 1e-2
        two_phase_gap = true
    end
    ori_is = HPRUC.read_benchmark(fstt, scale=false)


    ########## constructing the model and solve using HPRUC.optimize!
    ori_model1 = HPRUC.build_model(
        instance=ori_is,
        optimizer=Gurobi.Optimizer,
        formulation = HPRUC.Formulation(
            pwl_costs = HPRUC.KnuOstWat2018.PwlCosts(),
            ramping = HPRUC.DamKucRajAta2016.Ramping(),
        ),
        use_fom=false,
    )
    @info "Time window: $(ori_model1[:instance].time)"
    JuMP.set_optimizer_attribute(ori_model1, "OutputFlag", 1)
    JuMP.set_optimizer_attribute(ori_model1, "Threads", nthreads)

    constructive_obj = 0.0
    total_time = 0.0
    sol_feas1 = false
    try
        total_time = @elapsed begin 
            
            HPRUC.optimize!(ori_model1,
                HPRUC.XavQiuWanThi2019.Method(time_limit=7200.0, 
                        gap_limit=gap_limit, 
                        two_phase_gap=two_phase_gap,
                        max_violations_per_line=2,
                        max_violations_per_period=50,
                        ))
        end
        
        constructive_obj = objective_value(ori_model1)
        solution_starting = HPRUC.solution(ori_model1)
        sol_feas1 = HPRUC.validate(ori_is, solution_starting)
        
        printstyled("----------UC--------------\n")
        printstyled("  First obj: $(constructive_obj)\n"; color=:red)

    catch e
        println("Error during optimization: $e")
        constructive_obj = 0.0
        total_time = 0.0
        sol_feas1 = false
    end

    K = Threads.nthreads()
    open("uc_res.txt","a") do file
        println(file,"$(dataset_name) start $(constructive_obj) $(total_time) feasible_$(sol_feas1)")
    end
end

main()