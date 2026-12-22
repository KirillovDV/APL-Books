return function(t)
    t.stack()
    t.ok(t.ui()~=nil,"real KOReader UI")
    t.shot("smoke")
end
