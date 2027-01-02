local project = arg[0]:match("^(.*)[/\\]") or "."
package.path = project .. "/?.lua;" .. package.path

local p = require("paths").new(project, arg[1])
require("screenshots").fetch(p, arg[2], arg[3])
