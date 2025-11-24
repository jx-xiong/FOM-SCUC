module MyModule
export heuristic

using HDF5, SparseArrays
using JLD2
using HPRLP
using LinearAlgebra
using Statistics
using JuMP
using PyCall

subhour = false


float_type = Float32
obj_constant = float_type(0.0)
params = HPRLP.HPRLP_parameters()
params.time_limit = 30
params.stoptol = 1e-4 # can be adjusted as needed to higher accuracy such as 1e-9
params.device_number = 0
params.use_gpu = true
params.warm_up = false
params.use_Ruiz_scaling = false


function fix_inf_values!(A)
    # Define thresholds for what should be considered infinity
    large_threshold = 1e50  # Adjust based on your data scale
    small_threshold = -1e50
    
    # Replace large values with Inf
    A[A .> large_threshold] .= Inf
    A[A .< small_threshold] .= -Inf
    
    return A
end


function extract_instance_data_python(instance, presolve, mps_folder)
    """
    Call the Python script to extract data from the MPS file
    and save it in HDF5 format for Julia to read.
    """
    @info "Extracting data for instance: $(instance), presolve=$(presolve)"
    if presolve
        run(`python extract_data.py --folder $(mps_folder) --instance $(instance) --presolve`, wait=true)
    else
        run(`python extract_data.py --folder $(mps_folder) --instance $(instance)`, wait=true)
    end

    # read the presolve time from file
    presolve_time = 0.0
    if presolve
        open("presolve_time.txt", "r") do f
            presolve_time = parse(Float64, readline(f))
        end
    end
    @info "Presolve time: $(presolve_time) seconds"
    return presolve_time
end

function read_data_file()
    @info "Reading extracted data from file..."
    A = nothing
    h5open("A.h5", "r") do file
        row = read(file, "row") .+ 1  # Convert from 0-based to 1-based indexing
        col = read(file, "col") .+ 1  # Convert from 0-based to 1-based indexing
        data = read(file, "data")
        shape = read(file, "shape")
        
        # Create sparse matrix using Julia's sparse function
        A = sparse(row, col, data, shape[1], shape[2])
        
        println("Julia sparse matrix created:")
        # println(sparse_matrix)
        println("Size: ", size(A))
        println("Non-zero elements: ", nnz(A))
    end

    # Or read the HDF5-compatible file
    @load "data.jld2" c_I c_C c AL AU I_Idx C_Idx L U

    AL = fix_inf_values!(AL) # handle inf values, python inf mapped to 1e100 in julia
    AU = fix_inf_values!(AU)
    L = fix_inf_values!(L)
    U = fix_inf_values!(U)
    I_Idx .+= 1  # Convert to 1-based indexing
    C_Idx .+= 1  # Convert to 1-based indexing

    if float_type == Float32
        c_I = Float32.(c_I)
        c_C = Float32.(c_C) 
        AL = Float32.(AL)
        AU = Float32.(AU)
        L = Float32.(L)
        U = Float32.(U)
        A = Float32.(A)
        c = Float32.(c)
    end

    instance_data = Dict(
        "AL" => AL,
        "AU" => AU,
        "A" => A,
        "L" => L,
        "U" => U,
        "I_Idx" => I_Idx,
        "C_Idx" => C_Idx,
        "c_I" => c_I,
        "c_C" => c_C,
        "c" => c
    )

    return instance_data
end


function solve_subproblem_1_binary(c_I, mu, z_I, rho; fp=false)
    n_bin = length(c_I)
    x_I_star = ones(n_bin)
    
    if fp
        b = z_I
        x_I_star[b .< (1.0 .- b)] .= 0
    else 
        a = c_I .+ mu
        b = z_I 
        x_I_star[rho.*b .< a .+ rho .* (1.0 .- b)] .= 0
    end
    return x_I_star, nothing
end


function solve_subproblem_2_lp(instance_data, lp, scaling_info, mu, x_I, rho ; lambda_max=nothing, fp=false)
    AL = instance_data["AL"]
    AU = instance_data["AU"]
    A = instance_data["A"]
    L = instance_data["L"]
    U = instance_data["U"]
    I_Idx = instance_data["I_Idx"]
    C_Idx = instance_data["C_Idx"]

    obj_coeffs = zeros(length(I_Idx) + length(C_Idx))

    if fp
        tmp_coeffs = ones(length(I_Idx))
        tmp_coeffs[x_I .== 1] .= -1.0
        obj_coeffs[I_Idx] = tmp_coeffs
    else
        obj_coeffs[C_Idx] = instance_data["c_C"]
        tmp_coeffs = ones(length(I_Idx))
        tmp_coeffs[x_I .== 1] .= -1.0
        obj_coeffs[I_Idx] = -mu .+ tmp_coeffs .* rho
    end
    obj_coeffs = float_type.(obj_coeffs)

    result = HPRLP.run_lp_update(lp, scaling_info, obj_coeffs, params, lambda_max=lambda_max)

    sol = result.x

    return sol[C_Idx], sol[I_Idx], result.lambda_max
end

function solve_subproblem_2_binary(c_I, mu, z_I, rho; fp=false)
    n_bin = length(c_I)
    x_I_star = ones(n_bin)
    
    if fp
        b = z_I
        x_I_star[b .< (1.0 .- b)] .= 0
    else 
        # a = c_I .+ mu
        # b = z_I 
        # x_I_star[rho.*b .< a .+ rho .* (1.0 .- b)] .= 0
        x_I_star = round.(z_I + mu)
    end
    return x_I_star, nothing
end

function solve_subproblem_1_lp(instance_data, lp, scaling_info, mu, x_I, rho ; lambda_max=nothing, fp=false)
    AL = instance_data["AL"]
    AU = instance_data["AU"]
    A = instance_data["A"]
    L = instance_data["L"]
    U = instance_data["U"]
    I_Idx = instance_data["I_Idx"]
    C_Idx = instance_data["C_Idx"]

    obj_coeffs = zeros(length(I_Idx) + length(C_Idx))

    if fp
        tmp_coeffs = ones(length(I_Idx))
        tmp_coeffs[x_I .== 1] .= -1.0
        obj_coeffs[I_Idx] = tmp_coeffs
    else
        obj_coeffs[C_Idx] = instance_data["c_C"]
        tmp_coeffs = instance_data["c_I"]
        tmp_coeffs += rho / 2.0 .- rho .* (x_I -mu)
        obj_coeffs[I_Idx] = tmp_coeffs
    end
    obj_coeffs = float_type.(obj_coeffs)

    result = HPRLP.run_lp_update(lp, scaling_info, obj_coeffs, params, lambda_max=lambda_max)

    sol = result.x

    return sol[C_Idx], sol[I_Idx], result.lambda_max
end



function solve_milp_lagrangian_decomp(instance_data, lp, scaling_info; max_iter=2, tolerance=1e-3, z_I_init=nothing, lambda_max=nothing, fp=false)
    println("Starting Lagrangian Decomposition...")
    c_I = instance_data["c_I"]
    n_bin = length(c_I)
    mu = zeros(n_bin)
    best_dual_bound = Inf
    if z_I_init !== nothing
        z_I_star = copy(z_I_init)
    else
        z_I_star = zeros(n_bin)
    end
    z_I_prev = copy(z_I_star)

    rho = 0.8
    rho_min = 1e-4
    rho_max = 1e4
    converge = false
    x_I_star = zeros(n_bin)
    if !fp # admm
        for k in 1:max_iter
            x_C_star, x_I_star, lambda_max = solve_subproblem_1_lp(instance_data, lp, scaling_info, mu, z_I_star, rho, lambda_max=lambda_max, fp=fp)
            z_I_star, sp1_obj = solve_subproblem_2_binary(c_I, mu, x_I_star, rho, fp=fp)
            g = x_I_star .- z_I_star
            subgrad_norm = norm(g)
            mu .= mu .+ x_I_star - z_I_star
            primal_res = subgrad_norm
            dual_res = rho * norm(z_I_star .- z_I_prev)
            z_I_prev .= z_I_star
            if k % 1 == 0
                println("  Iter $(k): ",
                        "Subgrad Norm = $(round(mean(abs.(g)), digits=8)), ",
                        "rho = $(round(rho, digits=8)), ",
                        "Primal Res = $(round(primal_res, digits=8)), ",
                        "Dual Res = $(round(dual_res, digits=8)), ",
                        "mu Norm = $(round(norm(mu), digits=8))"
                )
            end
            if mean(abs.(g)) < tolerance 
                println("Converged! Subgradient norm $(round(mean(abs.(g)), digits=8)) < $tolerance")
                converge = true
                break
            end
        end
    end

    if !converge # if not converged for admm or using fp
        @info "running fp method..."
        max_iter = 5
        if !fp
            params.stoptol = 1e-6
        end
        for k in 1:max_iter
            z_I_star, sp1_obj = solve_subproblem_1_binary(c_I, mu, x_I_star, rho, fp=true)
            x_C_star, x_I_star, lambda_max = solve_subproblem_2_lp(instance_data, lp, scaling_info, mu, z_I_star, rho, lambda_max=lambda_max, fp=true)
            g = x_I_star .- z_I_star
            subgrad_norm = norm(g)
            if k % 1 == 0
                println("  Iter $(k): ",
                        "Subgrad Norm = $(round(mean(abs.(g)), digits=8)), "
                )
            end
            if mean(abs.(g)) < tolerance 
                println("Converged! Subgradient norm $(round(mean(abs.(g)), digits=8)) < $tolerance")
                converge = true
                break
            end
        end
    end

    return nothing, z_I_star, converge
end

function heuristic(instance, presolve, mps_folder, gurobi; verbose=false, fp=false)
    read_time = 0.0
    read_time += @elapsed begin
        presolve_time = extract_instance_data_python(instance, presolve, mps_folder)
    end
    
    read_time -= presolve_time
    total_time = presolve_time

    read_time += @elapsed begin
        instance_data = read_data_file()
        A = instance_data["A"]
        AL = instance_data["AL"]
        AU = instance_data["AU"]
        c = instance_data["c"]
        L = instance_data["L"]
        U = instance_data["U"]
        I_Idx = instance_data["I_Idx"]
    end
    
    total_time += @elapsed begin
        result, lp, scaling_info = HPRLP.run_lp_orig(A, AL, AU, c, L, U, obj_constant, params)
        lambda_max = result.lambda_max
        z_I_star = result.x[instance_data["I_Idx"]]
        params.stoptol = 1e-4
        best_bound, x_I_star, converge = solve_milp_lagrangian_decomp(instance_data, lp, scaling_info; max_iter=30, tolerance=1e-8, z_I_init=z_I_star, lambda_max=lambda_max, fp=fp)
    end
    if presolve
        mps_filepath = "$(mps_folder)/$(instance)_presolved.mps"
    else
        mps_filepath = "$(mps_folder)/$(instance).mps"
    end

    if verbose
        @info "Checking feasibility of solution..."
        is_feasible, obj_value, tmp_time = check_feasibility(mps_filepath, x_I_star)
    end
    

    if gurobi
        baseline_mps_filepath = "$(mps_folder)-noscale/$(instance).mps"
        obj_baseline1, time_baseline1 = baseline_milp_solution(baseline_mps_filepath; gap=0.005)
        obj_baseline2, time_baseline2 = baseline_milp_solution(baseline_mps_filepath; gap=0.01)
    else
        obj_baseline1 = Inf 
        time_baseline1 = Inf
        obj_baseline2 = Inf
        time_baseline2 = Inf
    end

    if verbose
        @info "$(length(x_I_star)) binary variables fixed."
        if is_feasible
            @info "The solution is feasible."
            println("Baseline: ", obj_baseline1, " using time $(time_baseline1)")
            if haskey(scaling, instance)
                scale = scaling[instance]
            else
                scale = 1.0
            end
            println("Heuristic: ", obj_value * scale, " using time $(total_time)")
            filename = "heuristic_res.txt"
            open(filename,"a") do file
                println(file,"$(instance) gurobi-0.005 $(obj_baseline1) $(time_baseline1) gurobi-0.01 $(obj_baseline2) $(time_baseline2) gpu $(obj_value * scale) $(total_time)")
            end
        else
            @info "The solution is infeasible."
            filename = "heuristic_res.txt"
            open(filename,"a") do file
                println(file,"$(instance) gurobi-0.005 $(obj_baseline1) $(time_baseline1) gurobi-0.01 $(obj_baseline2) $(time_baseline2) gpu $(Inf) $(Inf)")
            end
        end
    end

    return x_I_star, I_Idx, converge, presolve_time, read_time, total_time
end

end # module MyModule

if basename(PROGRAM_FILE) == basename(@__FILE__)
    using .MyModule
    MyModule.main()
end