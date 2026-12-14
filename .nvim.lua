vim.filetype.add({
  pattern = {
    [".*/roles/.*%.ya?ml"] = "yaml.ansible",
    [".*/playbooks/.*%.ya?ml"] = "yaml.ansible",
  },
})

local conform_ok, conform = pcall(require, "conform")
if conform_ok then
  conform.setup()
end
