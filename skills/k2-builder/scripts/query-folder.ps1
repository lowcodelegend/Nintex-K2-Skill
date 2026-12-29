# Dot-source after case-connection.ps1. Query SmartObjects live in <root>\Queries, beside Data, Views and Forms.
[void][Reflection.Assembly]::LoadFrom("$bin\SourceCode.Categories.Client.dll")
function Get-K2QueryFolder([string]$Root){$Root.TrimEnd('\')+'\Queries'}
function Use-K2Categories([scriptblock]$Work){
    $cs=New-Object SourceCode.Categories.Client.CategoryServer
    try{Open-K2Service $cs;& $Work $cs}finally{if($cs.Connection){$cs.Connection.Close()}}
}
function Get-K2CategoryPath($category){if($category.Path){$category.Path.TrimEnd('\')+'\'+$category.Name}else{$category.Name}}
# Create the folder when needed, then move the given objects into it. Objects already there stay untouched.
function Set-K2QueryFolder([string]$Root,[guid[]]$Ids=@()){
    $path=Get-K2QueryFolder $Root
    Use-K2Categories {
        param($cs)
        [void]$cs.FindCategoryIdByPathName($cs.GetCategoryManager(1,$true,$true),$path,'\',$true)
        $all=$cs.GetCategoryManager(1,$true,$true)
        $target=@($all.Categories|Where-Object {(Get-K2CategoryPath $_) -eq $path})
        if($target.Count -ne 1){throw "K2 did not return the folder $path."}
        foreach($id in $Ids){
            $links=@(foreach($category in $all.Categories){foreach($item in $category.DataList){
                if("$($item.DataType)" -eq 'SmartObject' -and $item.Guid -eq $id){[pscustomobject]@{path=(Get-K2CategoryPath $category);name=$item.Name}}}})
            if(!$links.Count){throw "K2 lists no folder for query $id."}
            if($links.path -contains $path){continue}
            [void]$cs.AddCategoryData($target[0],"$id",[SourceCode.Categories.Client.CategoryServer+dataType]::SmartObject,$links[0].name,$links[0].path,$true)
            Write-Output "Moved $($links[0].name) to $path."
        }
    }
}
function Remove-K2QueryFolder([string]$Root){
    $path=Get-K2QueryFolder $Root
    Use-K2Categories {
        param($cs)
        $folder=@($cs.GetCategoryManager(1,$true,$true).Categories|Where-Object {!$_.IsRoot -and (Get-K2CategoryPath $_) -eq $path})
        if(!$folder.Count){return}
        if(!$folder[0].HasLoadedData){[void]$cs.LoadCategoryData($folder[0])}
        if(!$folder[0].ChildCategoryIds.Count -and !$folder[0].DataList.Count){[void]$cs.DeleteCategory($folder[0]);Write-Output "Removed empty folder $path."}
    }
}
