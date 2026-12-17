(author "vitoryeso")
(why "Initialize Ship workspace")

(mount Std)

(open Std.Workspace)

(add
  (fn workspace () (returns Unit) (effects Graph)
    (do
      (let _gun (app (PackageName "gUn") (~source (PackageSource.HandWritten (RelDir "apps/gUn")))))
      (protect (~branch Branch.Any) (~policy BranchPolicy.scratch))
      (protect (~branch (Branch.Exact BranchName.live)) (~policy BranchPolicy.permissive))
      ())))
